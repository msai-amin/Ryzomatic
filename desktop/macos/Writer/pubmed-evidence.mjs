// Expert-labeled PubMedQA, custom polar subset. No labels or conclusions
// in the paper loader. Keep the original context sections separate.
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {existsSync, readFileSync, writeFileSync} from 'node:fs'
import {fileURLToPath} from 'node:url'
process.chdir(fileURLToPath(new URL('./evaluation/',import.meta.url)))
const hash=x=>createHash('sha256').update(x).digest('hex')
const bytes=readFileSync('ori_pqal.json')
assert.equal(hash(bytes),'8b3276be8942ebbd77f3ddcda12c1749bf0e490045a736fd8438ee40cf37a41d')
const key=s=>s.toLowerCase().replace(/[^\p{L}\p{N}]/gu,'')
const used=new Set()
for(const prefix of ['','holdout-','blind-','fresh-','unseen-','full-','focused-','reserved-',
  'cross-','premise-','polar-','independent-','confirm-','transfer-','sensitivity-','trace-',
  'alignment-','clauses-','complements-','semantic-','context-','denial-','divergent-','explicit-no-']){
  for(const p of JSON.parse(readFileSync(prefix+'papers.json'))){
    used.add(key(p.question))
    for(const t of p.paragraphs) if(t.length>=100) used.add(key(t))
  }
}
const confirm=process.env.PAPER_SET==='pubmed-confirm'
const reserved=process.env.PAPER_SET==='pubmed-reserved'
const final=process.env.PAPER_SET==='pubmed-final'
const sample=final?'pubmed-final':reserved?'pubmed-reserved':confirm?'pubmed-confirm':'pubmed'
if(confirm||reserved||final){
  const first=readFileSync('pubmed-papers.json','utf8')
  assert.equal(hash(first),'23db857139a065132bc2c948d7c41a962b8b0e82a4b9742db600accb03ed8cad')
  const earlier=JSON.parse(first)
  if(reserved||final){
    const second=readFileSync('pubmed-confirm-papers.json','utf8')
    assert.equal(hash(second),'bfbf0c1a90523184cc30d7e56fa0bde2404f39cbb314d3f0a0861f96d003d9fb')
    earlier.push(...JSON.parse(second))
  }
  if(final){
    const third=readFileSync('pubmed-reserved-papers.json','utf8')
    assert.equal(hash(third),'cfb05e215ddcdb323da27e43d3df40e66a2f76733e897a11d8e8d3247435b66e')
    earlier.push(...JSON.parse(third))
  }
  for(const p of earlier){
    used.add(key(p.question))
    p.paragraphs.forEach(t=>used.add(key(t)))
  }
}
const quota={yes:16,no:16,maybe:8}, papers=[], labels=[]
const corpus=Object.entries(JSON.parse(bytes)).map(([id,d])=>({id,d,rank:hash('writer-m7-v20:'+id)}))
for(const {id,d} of corpus.sort((a,b)=>a.rank.localeCompare(b.rank))){
  const question=d.QUESTION.trim(),label=d.final_decision
  if(!quota[label] || used.has(key(question)) || !/^(is|are|does|do|did|was|were|can|could|has|have|will|would) /i.test(question)) continue
  if(d.LABELS.some(s=>/conclu/i.test(s))) continue
  const paragraphs=d.CONTEXTS.map(s=>s.trim())
  if(!paragraphs.some(s=>/[.!?] [A-Z]/.test(s))||paragraphs.some(s=>used.has(key(s)))) continue
  used.add(key(question))
  paragraphs.forEach(s=>{if(s.length>=100)used.add(key(s))})
  quota[label]--
  papers.push({id,question,paragraphs})
  labels.push({id,label})
}
assert.deepEqual(quota,{yes:0,no:0,maybe:0})
const data=JSON.stringify(papers)
if(!confirm&&!reserved&&!final){
  assert.equal(hash(data),'23db857139a065132bc2c948d7c41a962b8b0e82a4b9742db600accb03ed8cad')
  assert.equal(hash(JSON.stringify(labels)),'f125a6ed72dff7aab168ccb49cfdb8dd940dd5ff50f4bde54d0fec8cc69a418b')
} else if(confirm){
  assert.equal(hash(data),'bfbf0c1a90523184cc30d7e56fa0bde2404f39cbb314d3f0a0861f96d003d9fb')
  assert.equal(hash(JSON.stringify(labels)),'b47fabe4d7231ba0e8d9d28c8ff2da170a362468f99ac0ed143864bd496a9bb7')
} else if(reserved){
  assert.equal(hash(data),'cfb05e215ddcdb323da27e43d3df40e66a2f76733e897a11d8e8d3247435b66e')
  assert.equal(hash(JSON.stringify(labels)),'a6d3e3383d0c4fc4ef4ddccd1da2ecbb586821c21dcfa57ba2925ec761a28d30')
} else {
  assert.equal(hash(data),'6b5d44a4209d4c8788788f57725444027e73bdcbd78749a9d8afeb95d2dcd6d5')
  assert.equal(hash(JSON.stringify(labels)),'22a614593fc15f25ced78709360b6af03f7ff97ea6cf710c4b2da4e9e9e718cf')
}
console.log('Inputs and decisions:',hash(data),hash(JSON.stringify(labels)))
if(!existsSync(sample+'-papers.json')) writeFileSync(sample+'-papers.json',data,{flag:'wx'})
assert.equal(readFileSync(sample+'-papers.json','utf8'),data)
let baseline
for(const name of process.argv.slice(2)){
  assert.match(name,/^revision\d+-(apple|verifier)$/)
  const rows=readFileSync(sample+'-papers-'+name+'.jsonl','utf8').trim().split('\n').map(JSON.parse)
  assert.deepEqual(rows.map(r=>r.id),papers.map(r=>r.id))
  const counts={},stages={}
  for(const [i,{strict:s,primary,pool}] of rows.entries()){
    const {label}=labels[i], p=papers[i], old=baseline?.[i]
    const a=counts[label]??={n:0,quoted:0,correct:0,wrong:0,abstain:0,errors:0}
    a.n++
    if(old){
      assert.deepEqual(primary,old.primary)
      assert.deepEqual(pool,old.pool)
      if(old.strict.sources.length && (s.text!==old.strict.text || JSON.stringify(s.sources)!==JSON.stringify(old.strict.sources))){
        console.log('Review changed quotation',name,p.id)
        process.exitCode=1
      }
      if(label!=='maybe'&&old.strict.polarity===(label==='yes')&&s.polarity!==old.strict.polarity){
        console.log('Review lost label match',name,p.id)
        process.exitCode=1
      }
    }
    if(s.error||s.blocked){a.errors++;process.exitCode=1;continue}
    assert.deepEqual(s.trace.map(t=>t.page),pool)
    for(const t of s.trace) stages[t.outcome]=(stages[t.outcome]??0)+1
    if(s.sources.length){
      assert(s.text && s.sources.every(k=>pool.includes(k)&&p.paragraphs[k].includes(s.text)))
      a.quoted++
    }
    if(typeof s.polarity!=='boolean'){a.abstain++;continue}
    assert.equal(s.sources.length,1)
    assert(s.trace.some(t=>t.outcome==='selected'&&t.page===s.sources[0]))
    if(label==='maybe'||s.polarity!==(label==='yes')){a.wrong++;process.exitCode=1}
    else a.correct++
  }
  console.log(name,JSON.stringify({counts,stages}))
  if(!counts.yes.correct||!counts.no.correct) process.exitCode=1
  baseline=rows
}
