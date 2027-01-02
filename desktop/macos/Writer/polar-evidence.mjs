// Independent sensitivity check: annotated yes/no evidence, not exact-span gold.
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {readFileSync,writeFileSync,existsSync} from 'node:fs'
import {createHash} from 'node:crypto'
import {fileURLToPath} from 'node:url'
process.chdir(fileURLToPath(new URL('./evaluation/',import.meta.url)))
const sha=s=>createHash('sha256').update(s).digest('hex')
const read=f=>JSON.parse(readFileSync(f+'.json'))
const normalized=s=>s.trim().replace(/\s+/gu,' ')
const key=s=>s.toLowerCase().replace(/[^\p{L}\p{N}]/gu,'')
const prior=['','holdout-','blind-','fresh-','unseen-','full-','focused-','reserved-','premise-']
const refs=prior.flatMap(p=>read(p+'paper-references'))
const ids=new Set([...refs,...read('edits')].map(r=>r.doc))
const titles=new Set([...refs,...read('cross-abstracts')].map(r=>key(r.title)))
const questions=new Set([...prior,'cross-'].flatMap(p=>read(p+'papers').map(r=>key(r.question))))
const explicitNo=process.env.PAPER_SET==='explicit-no'
const divergent=explicitNo||process.env.PAPER_SET==='divergent'
const denial=divergent||process.env.PAPER_SET==='denial'
const context=denial||process.env.PAPER_SET==='context'
const semantic=context||process.env.PAPER_SET==='semantic'
const complements=semantic||process.env.PAPER_SET==='complements'
const clauses=complements||process.env.PAPER_SET==='clauses'
const alignment=clauses||process.env.PAPER_SET==='alignment'
const trace=alignment||process.env.PAPER_SET==='trace'
const sensitivity=trace||process.env.PAPER_SET==='sensitivity'
const transfer=sensitivity||process.env.PAPER_SET==='transfer'
const confirm=transfer||process.env.PAPER_SET==='confirm'
const independent=confirm||process.env.PAPER_SET==='independent'
const prefix=explicitNo?'explicit-no':divergent?'divergent':denial?'denial':context?'context':semantic?'semantic':complements?'complements':clauses?'clauses':alignment?'alignment':trace?'trace':sensitivity?'sensitivity':transfer?'transfer':confirm?'confirm':independent?'independent':'polar'
const file='qasper-train-dev.tgz'
assert.equal(sha(readFileSync(file)),'a28fdf966db827bcee3d873107d6b6669864fb7ca8fbf73a192f5e39191bdb5a')
const docs=JSON.parse(execFileSync('tar',['-xOzf',file,'qasper-train-v0.3.json'],{maxBuffer:192*1024*1024}))
const candidates=[]
function addCorpus(corpus){
for(const [doc,paper] of Object.entries(corpus)){
  const paragraphs=[paper.abstract,...paper.full_text.flatMap(s=>s.paragraphs)].filter(Boolean).map(normalized)
  if(paragraphs.length<10) continue
  for(const q of paper.qas){
    const answers=q.answers.map(a=>a.answer), label=answers[0]?.yes_no
    const missing=answers.length>0 && answers.every(a=>a.unanswerable)
    if(!missing && (typeof label!=='boolean'||answers.some(a=>a.unanswerable||a.yes_no!==label))) continue
    const question=q.question.trim(),id=q.question_id
    if(!/^(?:do|does|did|is|are|was|were|can|could|has|have|will|would)\b/i.test(question)) continue
    const evidence=[...new Set(answers.flatMap(a=>a.evidence).map(e=>paragraphs.indexOf(normalized(e))).filter(i=>i>0))]
    if(missing||evidence.length) candidates.push({doc,title:paper.title,label:missing?null:label,evidence,id,question,paragraphs,rank:sha('polarity10:'+id)})
  }
}
}
addCorpus(docs)
const input=[],gold=[]
function select(includeMissing, pool=candidates, quota=8){
for(const c of pool.sort((a,b)=>a.rank.localeCompare(b.rank))){
  if(!includeMissing && c.label===null) continue
  const {id,doc,title,label,evidence,question,paragraphs}=c
  if(ids.has(doc)||titles.has(key(title))||questions.has(key(question))||gold.filter(r=>r.label===label).length>=quota) continue
  ids.add(doc); titles.add(key(title)); questions.add(key(question))
  input.push({id,question,paragraphs})
  gold.push({id,doc,label,evidence})
}
}
select(false)
assert.equal(gold.length,16)
assert.equal(sha(JSON.stringify(input)),'17b8f6a38e64b682b0ab5d9db1682b37a385e274554ea345b134ff0f5978261b')
assert.equal(sha(JSON.stringify(gold)),'6a99d8ed3bbce6921b29b3a5526faf9e7038658834d1418aae28099ae832a2e4')
if(independent){
  input.length=gold.length=0
  for(const c of candidates) c.rank=sha('independent11:'+c.id)
  select(true)
  assert.equal(gold.length,24)
  assert.equal(sha(JSON.stringify(input)),'62f1071335362449c9edbd2ab16014a9ec84692d5c1bef28da7dd3b9a3fdfda8')
  assert.equal(sha(JSON.stringify(gold)),'fff57dae44788907d9efe0800bf396f08eb5eebeef54d517ac70f3f7788daddd')
}
if(confirm){
  input.length=gold.length=0
  for(const c of candidates) c.rank=sha('confirm11:'+c.id)
  select(true)
  assert.equal(gold.length,24)
  assert.equal(sha(JSON.stringify(input)),'6f2dd53db3c6d06737bf2b77f08ed37276c6e3da39894a66860228df30f0569b')
  assert.equal(sha(JSON.stringify(gold)),'9d9da1ddc7435d7fe134bd3a96d5fbdf850d8ee8737c3e958d07274a1f2b3801')
}
if(transfer){
  addCorpus(JSON.parse(execFileSync('tar',['-xOzf',file,'qasper-dev-v0.3.json'],{maxBuffer:192*1024*1024})))
  input.length=gold.length=0
  for(const c of candidates) c.rank=sha('transfer12:'+c.id)
  select(true)
  assert.equal(gold.length,22)
  assert.equal(sha(JSON.stringify(input)),'2a89fa34f11e90526aefddbdd3f1525edc6584ab27e6513a21e389e53c40f63c')
  assert.equal(sha(JSON.stringify(gold)),'963b9dcec55b3e839d9fe7531016270eb23b6a92524947392358f2e9710e5601')
}
if(sensitivity){
  input.length=gold.length=0
  for(const c of candidates) c.rank=sha('sensitivity12:'+c.id)
  select(false)
  assert.equal(gold.length,16)
  assert.equal(sha(JSON.stringify(input)),'dca8b0d3572e9efae9e4d801cc75f4c4c92c80d402e4b24c5999cb9638b40abc')
  assert.equal(sha(JSON.stringify(gold)),'62074bc30b4d24ccb7d5bac5e181f41980312c8952d48015bbf3076c1501ba6a')
}
if(trace){
  input.length=gold.length=0
  for(const c of candidates) c.rank=sha('trace13:'+c.id)
  select(false)
  assert.equal(gold.length,16)
  assert.equal(sha(JSON.stringify(input)),'200a70a75e53c62f6b793083a79276f0aee5b5039b60762159dbc4b7c60212c5')
  assert.equal(sha(JSON.stringify(gold)),'aa083dcedeb19bcc403e1303e6df547840bebe4550372dbbb1bc0f2c08684130')
}
if(alignment){
  input.length=gold.length=0
  for(const c of candidates) c.rank=sha('alignment14:'+c.id)
  select(false)
  assert.equal(gold.length,16)
  assert.equal(sha(JSON.stringify(input)),'28ad9936e35ba1ba11be3ef452a0a40db1c09674da54c887c826b76749882d8c')
  assert.equal(sha(JSON.stringify(gold)),'2009ba870e9c50791f58da5abbd81e764937da28c65f2f29df1779b1c10f2520')
}
if(clauses){
  input.length=gold.length=0
  for(const c of candidates) c.rank=sha('clauses15:'+c.id)
  select(false)
  assert.equal(gold.length,16)
  assert.equal(sha(JSON.stringify(input)),'88874b889fea1693593261a5783b7e7b8d5faabca50503d86a26eee131114456')
  assert.equal(sha(JSON.stringify(gold)),'dafc2eeb691bf3d9d0809dea6a7d4738b4ef76a1e93309ea71fd9a0d983fd810')
}
// Separate, unpaired diagnostic. Select by question syntax only, never by
// retrieval success, gold evidence wording or a model's proposed answer.
if(complements){
  input.length=gold.length=0
  select(false,candidates.filter(c=>/\b(?:use|employ|utilize|perform|evaluate|conduct|collect|propose|show|find)\b.*\b(?:to|for|which|that|and)\b/i.test(c.question)))
  assert.equal(gold.length,8)
  assert.equal(sha(JSON.stringify(input)),'9e42cfd9d3ea6c5c8d24bc65d692123329417a9d6774892839420d212dcc7275')
  assert.equal(sha(JSON.stringify(gold)),'49c02407d2825cb8fc9ca01365e7b3b581c4dc658cc40552ee8ad339cab7ce70')
}
if(semantic){
  input.length=gold.length=0
  for(const c of candidates) c.rank=sha('semantic16:'+c.id)
  select(false)
  assert.equal(gold.length,16)
  assert.equal(sha(JSON.stringify(input)),'01abf86c8d03fb2140415c5a7e4e368de80345d9852fc479255a9b74b7e24d98')
  assert.equal(sha(JSON.stringify(gold)),'810c020992d6d4754e76d409eaa60fcbfa906d1bb310f0c28a403e205202f3c6')
}
// Require independent agreement on the verdict. Different cohorts
// have separate citation requirements. Do not send votes to the model.
if(context){
  assert.equal(sha(readFileSync('qasper-test.tgz')),'72a52a41193e2838b8074f80ac074b94f956b84886c36a61c58a7df4171bdd72')
  const test=JSON.parse(execFileSync('tar',['-xOzf','qasper-test.tgz','qasper-test-v0.3.json'],{maxBuffer:96*1024*1024}))
  function annotated(corpus,seed,mode='shared'){
    const fresh=[]
    for(const [doc,p] of Object.entries(corpus)){
      if(ids.has(doc)||titles.has(key(p.title)))continue
      const paragraphs=[p.abstract,...p.full_text.flatMap(s=>s.paragraphs)].filter(Boolean).map(normalized)
      if(paragraphs.length<10)continue
      for(const q of p.qas){
        const id=q.question_id,question=q.question.trim(),a=q.answers,label=a[0]?.answer.yes_no
        if(questions.has(key(question))||!/^(?:do|does|did|is|are|was|were|can|could|has|have|will|would)\b/i.test(question)) continue
        if(a.length<2||typeof label!=='boolean'||a.some(v=>!v.worker_id||v.worker_id===q.question_writer||v.answer.yes_no!==label||v.answer.unanswerable))continue
        if(new Set(a.map(v=>v.worker_id)).size!==a.length)continue
        const votes=new Map()
        for(const {answer} of a) for(const t of new Set(answer.evidence.map(normalized))){
          const k=paragraphs.indexOf(t)
          if(k>0)votes.set(k,(votes.get(k)??0)+1)
        }
        const evidence=[...votes].filter(([,n])=>n>=2).map(([k])=>k)
        if(!votes.size || (mode==='shared' && !evidence.length))continue
        if(mode==='divergent' && (evidence.length || a.filter(v=>v.answer.evidence.some(t=>paragraphs.indexOf(normalized(t))>0)).length<2))continue
        fresh.push({id,doc,title:p.title,question,paragraphs,label,evidence:mode==='shared'?evidence:[...votes.keys()],rank:sha(seed+id)})
      }
    }
    return fresh
  }
  input.length=gold.length=0
  select(false,annotated(test,'context17:'))
  assert.equal(gold.length,16)
  assert.equal(sha(JSON.stringify(input)),'9eb58f9be0c240b66b019136bb6d92e5eeac9ddbf45fcfb002516573acf406d9')
  assert.equal(sha(JSON.stringify(gold)),'893bc2d50607884e340d90cfec35bdd09ecd815a9a845f1c2f02b856e17496cd')
  if(denial){
    const dev=JSON.parse(execFileSync('tar',['-xOzf',file,'qasper-dev-v0.3.json'],{maxBuffer:192*1024*1024}))
    const corpus={...docs,...dev,...test}
    input.length=gold.length=0
    select(false,annotated(corpus,'retrieval18:'),3)
    assert.equal(sha(JSON.stringify(input)),'994b494b6b5725146dbf2ceb62ce5233986a385d5187a1c453b4cee9a22c654b')
    assert.equal(sha(JSON.stringify(gold)),'064eb4fd3f3a12f9b9c52a4ff5f177c77554dc498d5122f222f594eed193007b')
    // Separate diagnostic: unanimous verdict, but different body evidence.
    if(divergent){
      input.length=gold.length=0
      select(false,annotated(corpus,'retrieval18:','divergent'),5)
      assert.equal(sha(JSON.stringify(input)),'8d68f0fadde7b9619506ec88eae96af149748a4ffb10c3f550180391cb3ef953')
      assert.equal(sha(JSON.stringify(gold)),'b8bc0e5bb44cdf7008e138daee89367ce7592598bd79e3f49fae64f675f3b963')
      if(explicitNo){
        input.length=gold.length=0
        select(false,annotated(corpus,'negative19:','any'),5)
        assert.equal(sha(JSON.stringify(input)),'5a9395cd13c523569ae694ae8bc5d7d33f02663c62b5570276faef51b2843599')
        assert.equal(sha(JSON.stringify(gold)),'2f8558098114f04f8792b1f39ab56c93a44f4e2c120ae00e92b85e04e98a9cd1')
      }
    }
  }
}
if(!existsSync(prefix+'-papers.json')) writeFileSync(prefix+'-papers.json',JSON.stringify(input),{flag:'wx'})
assert.deepEqual(read(prefix+'-papers'),input)
if(process.argv[2]==='--rank'){
  const audit=read(prefix+'-review-final12')
  assert.deepEqual(audit.map(r=>r.id),gold.map(r=>r.id))
  const hits={before:0,after:0,review:0,eligible:0}
  for(const [i,r] of audit.entries()){
    assert.deepEqual([...r.before].sort(),[...r.after].sort())
    assert.deepEqual(r.review.slice(0,3),r.before.slice(0,3))
    if(gold[i].label===null) continue
    const matches=k=>gold[i].evidence.includes(k)
    if(r.before.some(matches)) hits.eligible++
    if(r.review.some(matches)) hits.review++
    for(const order of ['before','after']) if(r[order].slice(0,3).some(matches)) hits[order]++
  }
  console.log(prefix,hits)
  process.exit(0)
}
for(const run of process.argv.slice(2).filter(s=>s!=='--detail')){
  const rows=readFileSync(prefix+'-papers-'+run+'.jsonl','utf8').trim().split('\n').map(JSON.parse)
  assert.deepEqual(rows.map(r=>r.id),gold.map(r=>r.id))
  const traced=/^(trace12|revision1[3456789]|revision2[0123])-/.test(run)
  if(traced){
    const counts={},reference={},question={}
    const add=(map,k)=>map[k]=(map[k]??0)+1
    const stages=['readerGate','noCheck','Contradicted','Ambiguous','Provider declined','question','preflight','empty','attribution','relation','anchor','threshold','conflict','supported','citationMismatch','selected']
    for(const [i,row] of rows.entries()){
      const t=row.strict.trace
      assert.deepEqual(t.map(v=>v.page),row.pool)
      let furthest=-1
      for(const v of t){
        assert.notEqual(v.outcome,'notExamined')
        add(counts,v.outcome)
        if(gold[i].label!==null && gold[i].evidence.includes(v.page)){
          add(reference,v.outcome)
          furthest=Math.max(furthest,stages.indexOf(v.outcome))
        }
      }
      if(gold[i].label!==null){
        const outcome=stages[furthest]??'retrieval'
        add(question,outcome)
        if(process.argv.includes('--detail')) console.log(outcome,input[i].question)
      }
    }
    console.log('Trace',run,JSON.stringify({counts,reference,question}))
  }
  const candidate=run.startsWith('revision12-')
  const revision13=run.startsWith('revision13-')
  const revision14=run.startsWith('revision14-')
  const revision15=run.startsWith('revision15-')
  const revision16=run.startsWith('revision16-')
  const revision17=run.startsWith('revision17-')
  const revision23=run.startsWith('revision23-')
  const revision22=revision23||run.startsWith('revision22-')
  const revision21=revision22||run.startsWith('revision21-')
  const revision20=run.startsWith('revision20-')
  const revision19=run.startsWith('revision19-')
  const revision18=run.startsWith('revision18-')
  const paired=revision21||revision20||revision19||revision14||revision15||revision16||revision17||revision18
  const explicit=paired||revision13||candidate||/^revision11[bc]?-/.test(run)
  if(revision21 || revision20 || revision19 || (revision18 && !explicitNo) || (revision17 && !denial) || (revision16 && !context) || (revision15 && !complements) || (revision14 && !clauses) || (revision13 && !alignment) || (explicit && !sensitivity && (candidate || !transfer))){
    // The first three cohorts skipped revision 13.
    const prior=revision23?'revision22-':revision22?'revision21-':revision21?'revision20-':revision20?'revision19-':revision19?'revision18-':revision18?'revision17-':revision17?'revision16-':revision16?'revision15-':revision15?'revision14-':revision14?(transfer?'revision13-':'revision12-'):
      revision13?(transfer?'trace12-':'revision12-'):candidate?'revision11c-':'revision10-'
    const baseline=readFileSync(prefix+'-papers-'+prior+run.split('-')[1]+'.jsonl','utf8').trim().split('\n').map(JSON.parse)
    assert.deepEqual(baseline.map(r=>r.id),rows.map(r=>r.id))
    for(const [i,r] of rows.entries()){
      const old=baseline[i],g=gold[i]
      assert.deepEqual(r.primary,old.primary)
      assert.deepEqual(paired&&!revision16&&!revision18?r.pool:r.pool.slice(0,old.pool.length),old.pool)
      if(revision16||revision18){
        assert(r.pool.length<=old.pool.length+3 && r.pool.length<=(revision18?16:13))
        assert.equal(new Set(r.pool).size,r.pool.length)
      }
      if(paired && g.label===null && !old.strict.sources.length) assert.equal(r.strict.sources.length,0)
      if((candidate || revision13 || paired) && old.strict.sources.length){
        assert.equal(r.strict.text,old.strict.text)
        if(paired && typeof old.strict.polarity==='boolean') assert.equal(r.strict.polarity,old.strict.polarity)
        assert.deepEqual(r.strict.sources,old.strict.sources)
        if(revision19||revision20||revision21) for(const alt of old.strict.alternatives??[]) {
          assert(r.strict.alternatives?.some(c=>c.page===alt.page && c.span===alt.span),'Lost verified alternative citation')
        }
      }
      if(g.label!==null && old.strict.sources.some(k=>g.evidence.includes(k)) &&
         !r.strict.sources.some(k=>g.evidence.includes(k))){
        console.log('Lost reference citation',g.doc)
        process.exitCode=1
      }
    }
    const coverage=data=>data.filter((r,i)=>gold[i].label!==null&&r.strict.sources.length).length
    if(coverage(rows)<coverage(baseline)){
      console.log('Reduced coverage',coverage(baseline),coverage(rows))
      process.exitCode=1
    }
  }
  if(revision18||revision19||revision20||revision21){
    let citations=0,additionalMatches=0
    for(const [i,{strict:s,pool}] of rows.entries()){
      const pages=new Set(s.sources)
      let additional=false
      for(const {page,span} of s.alternatives??[]){
        assert(typeof s.polarity==='boolean' && s.sources.length===1 && s.alternatives.length<=2)
        assert(!pages.has(page)&&pool.includes(page)&&span&&input[i].paragraphs[page].includes(span))
        assert(s.trace.some(t=>t.page===page&&t.windows.supported>0))
        pages.add(page)
        citations++
        if(gold[i].evidence.includes(page))additional=true
      }
      if(additional && s.polarity===gold[i].label && !s.sources.some(k=>gold[i].evidence.includes(k))) additionalMatches++
    }
    console.log('Secondary citations only',JSON.stringify({citations,additionalMatches}))
  }
  for(const label of independent&&!sensitivity?[true,false,null]:[true,false]){
    let retrieved=0,answered=0,cited=0,errors=0,correct=0,grounded=0,classified=0
    for(const [i,{pool,strict:s}] of rows.entries()){
      const g=gold[i]
      if(g.label!==label) continue
      if(pool.some(k=>g.evidence.includes(k))) retrieved++
      if(s.error||s.blocked){errors++;process.exitCode=1;continue}
      if(!s.sources.length) continue
      assert(s.text && s.sources.every(k=>pool.includes(k)&&input[i].paragraphs[k].includes(s.text)))
      answered++
      const overlap=s.sources.some(k=>g.evidence.includes(k))
      if(overlap) cited++
      if(explicit && typeof s.polarity==='boolean'){
        classified++
        assert.equal(typeof s.polarity,'boolean')
        if(s.polarity===label) {
          correct++
          if(overlap) grounded++
          else if(revision15 || revision16 || revision17 || revision18 || revision19 || revision20 || revision21) process.exitCode=1
        } else process.exitCode=1
      }
      if(!traced) console.log(g.doc,s.polarity,input[i].question,s.text)
    }
    console.log(run,JSON.stringify({label,total:gold.filter(g=>g.label===label).length,retrieved,answered,cited,errors,...(explicit?{classified,correct,grounded}:{})}))
    if(explicit && label!==null && !grounded) process.exitCode=1
    if(label===null && answered) process.exitCode=1
  }
}
