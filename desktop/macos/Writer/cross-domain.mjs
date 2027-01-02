import assert from 'node:assert/strict'
import {readFileSync,writeFileSync,existsSync} from 'node:fs'
import {createHash} from 'node:crypto'
import {fileURLToPath} from 'node:url'
process.chdir(fileURLToPath(new URL('./evaluation/',import.meta.url)))
const read=f=>JSON.parse(readFileSync(f+'.json'))
const hash=x=>createHash('sha256').update(JSON.stringify(x)).digest('hex')
const key=s=>s.toLowerCase().replace(/[^\p{L}\p{N}]/gu,'')
const cases=read('../cross-domain')
// Only the explicit fixture setup command contacts OpenAlex, never scoring or inference.
const prepare=process.argv[2]==='--prepare'
async function collect() {
  const sources=[]
  for(const {id} of cases){
    assert.match(id,/^https:\/\/openalex\.org\/W\d+$/)
    const response=await fetch('https://api.openalex.org/works/'+id.split('/').at(-1),{signal:AbortSignal.timeout(20000)})
    assert.ok(response.ok,id+' HTTP '+response.status)
    const record=await response.json(),words=[]
    assert.equal(record.id,id)
    for(const [word,positions] of Object.entries(record.abstract_inverted_index))
      for(const position of positions) words[position]=word
    sources.push({id,title:record.title,doc:record.doi,field:record.primary_topic.field.display_name,text:words.join(' ')})
  }
  return sources
}
const sources=prepare && !existsSync('cross-abstracts.json') ? await collect() : read('cross-abstracts')
const prior=['','holdout-','blind-','fresh-','unseen-']
const titles=new Set(prior.flatMap(p=>read(p+'paper-references').map(r=>key(r.title))))
const questions=new Set(prior.flatMap(p=>read(p+'papers').map(r=>key(r.question))))
const documents=new Set(),input=[],labels=[]
for(const {id,doc,field,questions:[positive,gold,negative]} of cases) {
  const source=sources.find(s=>s.id===id)
  assert.equal(source.doc,doc)
  assert.equal(source.field,field)
  assert(!titles.has(key(source.title)) && !documents.has(doc))
  titles.add(key(source.title))
  documents.add(doc)
  const paragraphs=[]
  for(const {segment} of new Intl.Segmenter('en',{granularity:'sentence'}).segment(source.text)){
    if(!paragraphs.length || (paragraphs.at(-1)+segment).length>650) paragraphs.push('')
    paragraphs[paragraphs.length-1]+=segment
  }
  assert(paragraphs.every(s=>s.length<=1200) && paragraphs.some(s=>s.includes(gold)))
  for(const question of [positive,negative]){
    assert(!questions.has(key(question)))
    questions.add(key(question))
    const uid=hash([doc,question])
    input.push({id:uid,question,paragraphs})
    labels.push({doc,field,gold:question===positive?gold:null})
  }
}
assert.equal(documents.size,18)
assert.equal(hash(input),'86c2ed2767a3059ec08030b519a41032d271cfefc72fb7cc1e513da49f61c1ca')
assert.equal(hash(labels),'0cfa6cf41a076fd862bbfe63ae25e9d2e377439f41669ccb9505e6ba3e5b746a')
console.log('Cross-domain inputs and labels:',hash(input),hash(labels))
if(prepare && !existsSync('cross-abstracts.json')) writeFileSync('cross-abstracts.json',JSON.stringify(sources),{flag:'wx'})
if (!existsSync('cross-papers.json')) writeFileSync('cross-papers.json',JSON.stringify(input),{flag:'wx'})
assert.deepEqual(read('cross-papers'),input)
const rows=name=>readFileSync('cross-papers-'+name+'.jsonl','utf8').trim().split('\n').map(JSON.parse)
let pool
for(const name of process.argv.slice(prepare?3:2)) {
  const run=rows(name)
  assert.deepEqual(run.map(r=>r.id),input.map(r=>r.id))
  pool??=run.map(r=>r.pool)
  assert.deepEqual(pool,run.map(r=>r.pool))
  const baseline=name.startsWith('revision23-')?rows(name.replace('revision23-','revision22-')):
    name.startsWith('revision22-')?rows(name.replace('revision22-','revision21-')):
    name.startsWith('revision21-')?rows(name.replace('revision21-','revision20-')):
    name.startsWith('revision20-')?rows(name.replace('revision20-','revision19-')):
    name.startsWith('revision19-')?rows(name.replace('revision19-','revision18-')):
    name.startsWith('revision18-')?rows(name.replace('revision18-','revision17-')):
    name.startsWith('revision17-')?rows(name.replace('revision17-','revision16-')):
    name.startsWith('revision16-')?rows(name.replace('revision16-','revision15-')):
    name.startsWith('revision15-')?rows(name.replace('revision15-','revision14-')):
    name.startsWith('revision14-')?rows(name.replace('revision14-','revision13-')):
    name.startsWith('revision13-')?rows(name.replace('revision13-','revision12-')):
    name.startsWith('revision12-')?rows(name.replace('revision12-','revision11c-')):
    /^revision11c?-/.test(name)?rows(name.replace(/^revision11c?-/,'revision10-')):
    name.startsWith('revision10-')?rows(name.replace('revision10-','revision9-')):
    name.startsWith('revision9-')?rows(name.replace('revision9-','revision8-')):
    name.startsWith('revision8-')?rows(name.replace('revision8-','revision7-')):
    name.startsWith('revision7-')?rows(name.replace('revision7-','revision6-')):null
  const scores={}
  for(const [i,{strict:s,id}] of run.entries()) {
    const {doc,field,gold}=labels[i]
    const score=scores[field]??={exact:0,answered:0,falseAccepts:0,refused:0,errors:0}
    const returned=s.sources.length>0
    if(returned) assert(s.text && s.sources.every(k=>pool[i].includes(k)&&input[i].paragraphs[k].includes(s.text)))
    if (s.error || s.blocked) { score.errors++; process.exitCode=1 }
    else if (gold) {
      if(returned) score.answered++
      if(returned && s.text.trim()===gold) score.exact++
    } else if (returned) {
      score.falseAccepts++
      console.log('Unsupported:',doc,input[i].question,s.text)
      process.exitCode=1
    } else score.refused++
    if (baseline) {
      const b=baseline[i].strict
      assert.equal(baseline[i].id,id)
      assert.deepEqual(baseline[i].pool,(name.startsWith('revision17-')||name.startsWith('revision19-')||name.startsWith('revision20-')||name.startsWith('revision21-')||name.startsWith('revision22-')||name.startsWith('revision23-'))?run[i].pool:run[i].pool.slice(0,baseline[i].pool.length))
      assert.deepEqual(baseline[i].primary,run[i].primary)
      if(name.startsWith('revision8-') && gold && (!returned || s.text.trim()!==gold)) process.exitCode=1
      if (gold && b.sources.length && (!returned || (b.text===gold && (s.text!==gold || !b.sources.every(k=>s.sources.includes(k)))))) {
        console.log('Lost answer or citation:',doc)
        process.exitCode=1
      }
    }
  }
  console.log(name,JSON.stringify(scores))
}
