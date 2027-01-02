// Select before inference. Keep references out of the input to the Swift runner.
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {createHash} from 'node:crypto'
import {readFileSync,writeFileSync} from 'node:fs'
import {fileURLToPath} from 'node:url'
process.chdir(fileURLToPath(new URL('./evaluation/',import.meta.url)))
const sha=value=>createHash('sha256').update(value).digest('hex')
if (process.argv[2]==='--check-counts') {
  const read=name=>readFileSync(name+'.jsonl','utf8').trim().split('\n').map(line=>JSON.parse(line))
  for (const model of ['verifier','apple','llama','qwen']) {
    const reference=new Map()
    for(const prefix of ['','holdout-','blind-','fresh-','unseen-']) {
      const questions=JSON.parse(readFileSync(prefix+'papers.json'))
      const results=read(prefix+'papers-'+(prefix?'revision6-':'revision6b-')+model)
      assert.deepEqual(results.map(r=>r.id),questions.map(r=>r.id))
      questions.forEach(({question,id},i)=>{
        if (/\b(?:how many|number of)\b/i.test(question)) reference.set(id,results[i])
      })
    }
    const rerun=read('counts-papers-revision6-'+model)
    assert.deepEqual(rerun.map(r=>r.id),[...reference.keys()])
    for (const row of rerun) {
      const old=reference.get(row.id)
      assert.deepEqual(row.primary,old.primary)
      assert.deepEqual(row.pool,old.pool)
      const answer=({ms,...result})=>result
      assert.deepEqual(answer(row.strict),answer(old.strict),model+' '+row.id)
    }
    console.log(model,'matched all',rerun.length,'numerical results')
  }
  process.exit(0)
}
const archive='qasper-test.tgz'
assert.equal(sha(readFileSync(archive)),'72a52a41193e2838b8074f80ac074b94f956b84886c36a61c58a7df4171bdd72')
const docs=JSON.parse(execFileSync('tar',['-xOzf',archive,'qasper-test-v0.3.json'],{maxBuffer:96*1024*1024}))
const normalized=s=>s.trim().replace(/\s+/gu,' ')
const unseen=process.env.PAPER_SET==='unseen'
const premise=process.env.PAPER_SET==='premise'
const reserved=premise || process.env.PAPER_SET==='reserved'
const focused=reserved || process.env.PAPER_SET==='focused'
const full=focused || process.env.PAPER_SET==='full'
const fresh=unseen || full || process.env.PAPER_SET==='fresh'
const titleKey=s=>normalized(s).toLowerCase().replace(/[^\p{L}\p{N}]/gu,'')
let corpus=docs
if (fresh) {
  const file='qasper-train-dev.tgz'
  assert.equal(sha(readFileSync(file)),'a28fdf966db827bcee3d873107d6b6669864fb7ca8fbf73a192f5e39191bdb5a')
  const dev=JSON.parse(execFileSync('tar',['-xOzf',file,full?'qasper-train-v0.3.json':'qasper-dev-v0.3.json'],{maxBuffer:192*1024*1024}))
  const titles=new Set(Object.values(docs).map(d=>titleKey(d.title)))
  if(full) for(const paper of JSON.parse(readFileSync('cross-abstracts.json'))) titles.add(titleKey(paper.title))
  corpus={}
  for(const [id,d] of Object.entries(dev)) {
    const key=titleKey(d.title)
    if (docs[id] || !key || titles.has(key)) continue
    titles.add(key)
    corpus[id]=d
  }
}
const candidates=[]
for (const [doc,paper] of Object.entries(corpus)) {
  const paragraphs=[paper.abstract,...paper.full_text.flatMap(s=>s.paragraphs)].filter(Boolean).map(normalized)
  for (const q of paper.qas) {
    const answers=q.answers.map(a=>a.answer)
    if (answers.length<(full?1:2) || !q.question.trim()) continue
    const missing=answers.every(a=>a.unanswerable)
    if (!missing && answers.some(a=>a.unanswerable)) continue
    const spans=answers.filter(a=>a.extractive_spans.length===1).map(a=>normalized(a.extractive_spans[0]))
    const gold=[...new Set(spans.filter(s=>s && spans.filter(t=>t===s).length>=(full?1:2) && paragraphs.some(p=>p.includes(s))))]
    if(full && (paragraphs.length<10 || gold.some(s=>paragraphs[0].includes(s)))) continue
    if (!missing && !gold.length) continue
    const id=q.question_id
    candidates.push({id,doc,title:paper.title,question:q.question.trim(),paragraphs,gold,missing,key:sha('build28:'+id)})
  }
}
assert.ok(['original','holdout','blind','fresh','unseen','full','focused','reserved','premise'].includes(process.env.PAPER_SET??'original'),'Unknown academic sample')
const blind=process.env.PAPER_SET==='blind'
const holdout=blind || process.env.PAPER_SET==='holdout'
const prefix=premise?'premise-':reserved?'reserved-':focused?'focused-':full?'full-':unseen?'unseen-':fresh?'fresh-':blind?'blind-':holdout?'holdout-':''
const selected=[],seen=new Set(),questions=new Set()
function select(count,negatives=count) {
for (const missing of [true,false]) {
  const quota=missing?negatives:count
  let n=0
  for (const item of candidates.filter(c=>c.missing===missing).sort((a,b)=>a.key.localeCompare(b.key))) {
    if (seen.has(item.doc) || questions.has(item.question)) continue
    seen.add(item.doc)
    questions.add(item.question)
    selected.push(item)
    if (++n===quota) break
  }
  assert.equal(n,quota)
}
selected.sort((a,b)=>a.key.localeCompare(b.key))
}
if(full) {
  const prior=['','holdout-','blind-','fresh-','unseen-']
  const titles=new Set(), priorQuestions=new Set()
  for(const p of prior) {
    for(const r of JSON.parse(readFileSync(p+'paper-references.json'))) {
      seen.add(r.doc)
      titles.add(titleKey(r.title))
    }
  }
  for(const p of [...prior,'cross-']) for(const r of JSON.parse(readFileSync(p+'papers.json'))) priorQuestions.add(titleKey(r.question))
  for(const c of candidates) {
    if(titles.has(titleKey(c.title))) seen.add(c.doc)
    if(priorQuestions.has(titleKey(c.question))) questions.add(c.question)
    c.key=sha('full28:'+c.id)
  }
  select(12)
  if(reserved) {
    for(const r of JSON.parse(readFileSync('focused-paper-references.json'))) seen.add(r.doc)
    for(const r of JSON.parse(readFileSync('focused-papers.json'))) priorQuestions.add(titleKey(r.question))
    selected.length=0
    if(premise) {
      for(const r of JSON.parse(readFileSync('reserved-paper-references.json'))) seen.add(r.doc)
      for(const r of JSON.parse(readFileSync('reserved-papers.json'))) priorQuestions.add(titleKey(r.question))
    }
    for(const c of candidates) {
      if(premise) {
        c.key=sha('premise28:'+c.id)
        if(priorQuestions.has(titleKey(c.question)) || (c.missing && !/^(?:do|does|did|is|are|was|were|can|could|has|have|will|would)\b/i.test(c.question))) questions.add(c.question)
        continue
      }
      c.key=sha('roles28:'+c.id)
      if(priorQuestions.has(titleKey(c.question)) || !/\b(?:datasets?|corpus|corpora|languages?|baseline|training data|genres?|models?|methods?|systems?|features?)\b/i.test(c.question)) questions.add(c.question)
    }
    select(12)
  } else if(focused) {
    selected.length=0
    for(const c of candidates) if(!/^which /i.test(c.question)) questions.add(c.question)
    select(8)
  }
} else select(fresh?16:32)
if (unseen) {
  selected.length=0
  const prior=new Set(['','holdout-','blind-','fresh-'].flatMap(p=>
    JSON.parse(readFileSync(p+'papers.json')).map(r=>titleKey(r.question))))
  for (const c of candidates) if (prior.has(titleKey(c.question))) questions.add(c.question)
  select(16,4)
}
if (holdout) {
  const titles=new Set(selected.map(s=>normalized(s.title).toLowerCase()))
  for (const {doc} of JSON.parse(readFileSync('edits.json'))) {
    seen.add(doc)
    titles.add(normalized(docs[doc].title).toLowerCase())
  }
  for (const c of candidates) {
    if (titles.has(normalized(c.title).toLowerCase())) seen.add(c.doc)
    c.key=sha('independent28:'+c.id)
  }
  selected.length=0
  select(16)
  if (blind) {
    for (const s of selected) titles.add(normalized(s.title).toLowerCase())
    for (const c of candidates) {
      if (titles.has(normalized(c.title).toLowerCase())) seen.add(c.doc)
      c.key=sha('blind28:'+c.id)
    }
    selected.length=0
    select(16,6)
  }
}
const input=JSON.stringify(selected.map(({id,question,paragraphs})=>({id,question,paragraphs})))
const manifest=selected.map(({doc,id,title,gold,missing})=>({doc,id,title,gold,missing}))
const fingerprint=sha(input)
if (premise) {
  assert.equal(fingerprint,'b9db9d8c40d8bdcff2b3411ae07ccd08c2ff1688d43ef8fc28c05dcdff8dd50f')
  assert.equal(sha(JSON.stringify(manifest)),'51fd299c69fb029156b709977f9470a269198b21d6d66c4ee51c9df865770155')
} else if (reserved) {
  assert.equal(fingerprint,'f71c1384921b2e61ee5c8f0588546acbc4f333d718714404a79900cd0011df49')
  assert.equal(sha(JSON.stringify(manifest)),'2aff936800106b9999297861f7ca4580ac6e2c7370113c8097a1c6ac7b75ea79')
} else if (focused) {
  assert.equal(fingerprint,'6fcddfb0f08e0469202d9ac638126e0209828ec7866d496c2149d91e8d8391e4')
  assert.equal(sha(JSON.stringify(manifest)),'11d54bad6ae8b6966135645a2a58dbf526fc06710b47baf3fc30cd39f0f836a0')
} else if (full) {
  assert.equal(fingerprint,'3aed0e3b26a3feafc28d66332242b66e6ffdef606e4c1d31a2befef6ecf5e8da')
  assert.equal(sha(JSON.stringify(manifest)),'44d2c1ccdac50d4d7356f2eec1a821113064b4c9aaf367daaa587c706f97da42')
} else if (unseen) {
  assert.equal(selected.length,20)
  assert.equal(fingerprint,'70cb5f3f429310c382cd3d848e67e903a343d0511a1af89bf2680308701e1342')
  assert.equal(sha(JSON.stringify(manifest)),'4382230459f83e416ca3e6d99d09e91c55bfe6e99ad377c29c5d8508e115a784')
} else if (fresh) {
  assert.equal(selected.length,32)
  assert.equal(fingerprint,'45a1f7e4aec4595dec870d105354c7288036cf9a80bf3583088ff33d24654cdf')
  assert.equal(sha(JSON.stringify(manifest)),'b720ed133ce0e1fc0f007d67a80f4348b024c4b2c12da5e6968a280441420284')
} else if (blind) {
  assert.equal(selected.length,22)
  assert.equal(fingerprint,'f62581c47d11e015ec3472a6130965109d13f68a46ae20759aa7a94891067c7b')
  assert.equal(sha(JSON.stringify(manifest)),'c1d493b97c862c24760f62d91fd8021969a6404008212555704aa242da91c9f6')
} else if (holdout) {
  assert.equal(fingerprint,'e070cb08a2115ef32a4b089febf5e81801f00fc1a3d3820a3a24ff3f8c907bc4')
  assert.equal(sha(JSON.stringify(manifest)),'340eced71f022f3c2cb4d6843f7b4234ac31492ec302f403f35129b6f893e5ee')
} else {
  assert.equal(fingerprint,'d40e0bc17efe6091587633df300a7ca43ff5acf501d4af576aaf661bc36d5493')
  assert.equal(sha(JSON.stringify(manifest)),'6aa738b9372234c79fdec1b0db7276c6268d53ea3c01d5b2c82e5a34f964e281')
}
assert.equal(new Set(selected.map(s=>s.doc)).size,selected.length)
console.log('Unique papers:',selected.length,'input:',fingerprint,'labels:',sha(JSON.stringify(manifest)))
if (process.argv[2]==='--edits') {
  const pairs=[]
  const sentences=new Intl.Segmenter('en',{granularity:'sentence'})
  for (const doc of Object.keys(docs).sort((a,b)=>sha('edit28:'+a).localeCompare(sha('edit28:'+b)))) {
    if (seen.has(doc)) continue
    const verb=/\b([Ww]e) (propose|present|describe|introduce|demonstrate|show|develop|provide|report|evaluate|use|study|find|investigate)\b/
    const original=[...sentences.segment(normalized(docs[doc].abstract??''))].map(s=>s.segment.trim())
      .find(s=>verb.test(s) && s.length>=75 && s.length<=280 && s.endsWith('.') && !s.includes('BIBREF'))
    if (!original) continue
    const changed=original.replace(verb,(_,subject,v)=>subject+' '+(v==='study'?'studies':v+'s'))
    pairs.push({doc,original,changed})
    if (pairs.length===16) break
  }
  assert.equal(pairs.length,16)
  const edits=JSON.stringify(pairs)
  assert.equal(sha(edits),'02df1005a65f5adb2100be3549d9b4b8259184ab78946079ca798964b9cf027f')
  console.log('Additional original and altered pairs:',pairs.length,'input:',sha(edits))
  writeFileSync('edits.json',edits)
  process.exit(0)
}
if (process.argv.length===2) {
  writeFileSync(prefix+'papers.json',input)
  writeFileSync(prefix+'paper-references.json',JSON.stringify(manifest))
}
let referencePools
for (const name of process.argv.slice(2)) {
  assert.equal(sha(readFileSync(prefix+'papers.json')),fingerprint)
  const rows=readFileSync(prefix+'papers-'+name+'.jsonl','utf8').trim().split('\n').map(line=>JSON.parse(line))
  assert.deepEqual(rows.map(r=>r.id),selected.map(s=>s.id))
  const pools=rows.map(r=>r.pool)
  referencePools??=pools
  assert.deepEqual(pools,referencePools,'Different evidence pools across providers')
  const retrieved=selected.filter((s,i)=>s.gold.some(g=>pools[i].some(k=>Array.from(s.paragraphs[k]).slice(0,1200).join('').includes(g)))).length
  const primaryHits=selected.filter((s,i)=>s.gold.some(g=>(rows[i].primary??pools[i]).some(k=>Array.from(s.paragraphs[k]).slice(0,1200).join('').includes(g)))).length
  console.log(name,'primary',primaryHits,'expanded',retrieved,'of',selected.filter(s=>!s.missing).length,'passage IDs:',sha(JSON.stringify(pools)))
  const revision3=/^revision3b?-/.test(name)
  const revision4=name.startsWith('revision4-')
  const revision5=name.startsWith('revision5-')
  const revision6=/^revision6b?-/.test(name)
  const revision23=name.startsWith('revision23-')
  const revision22=revision23||name.startsWith('revision22-')
  const revision21=revision22||name.startsWith('revision21-')
  const revision20=name.startsWith('revision20-')
  const revision19=name.startsWith('revision19-')
  const revision18=name.startsWith('revision18-')
  const revision17=name.startsWith('revision17-')
  const revision16=name.startsWith('revision16-')
  const revision15=name.startsWith('revision15-')
  const revision14=name.startsWith('revision14-')
  const revision13=name.startsWith('revision13-')
  const revision12=name.startsWith('revision12-')
  const revision11=/^revision11c?-/.test(name)
  const revision10=name.startsWith('revision10-')
  const revision9=name.startsWith('revision9-') && !premise
  const revision8=name.startsWith('revision8-') && !reserved
  const revision7=name.startsWith('revision7-') && !full
  const fixedRetrieval=revision21 || revision20 || revision19 || revision7 || revision8 || revision10 || revision12 || revision13 || revision14 || revision15 || revision17
  if (revision18 || revision16 || revision11 || revision9 || fixedRetrieval || revision6 || (revision5 && !unseen) || (revision4 && !fresh) || revision3 || (/^(candidate|retest)-/.test(name) && !blind)) {
    const prior=revision23?'revision22-':revision22?'revision21-':revision21?'revision20-':revision20?'revision19-':revision19?'revision18-':revision18?'revision17-':revision17?'revision16-':revision16?'revision15-':revision15?'revision14-':revision14?'revision13-':revision13?'revision12-':revision12?'revision11c-':revision11?'revision10-':revision10?'revision9-':revision9?'revision8-':revision8?'revision7-':revision7?(prefix?'revision6-':'revision6b-'):revision6?'revision5-':revision5?'revision4-':revision4?'revision3b-':revision3?'retest-':''
    const baseline=readFileSync(prefix+'papers-'+prior+name.split('-')[1]+'.jsonl','utf8').trim().split('\n').map(line=>JSON.parse(line))
    if (revision3 || fixedRetrieval) assert.deepEqual(pools,baseline.map(r=>r.pool),'Expanded pool changed')
    assert.deepEqual(rows.map(r=>[r.id,r.primary]),baseline.map(r=>[r.id,r.primary??r.pool]),'Original retrieval changed')
    const exact=(s,v)=>v.sources.length && s.gold.includes(normalized(v.text))
    const lost=[],gained=[],newAccepts=[],changedSources=[],lostCoverage=[],targetGains=[]
    for (const [i,s] of selected.entries()) {
      const before=baseline[i].strict,after=rows[i].strict
      assert.ok(pools[i].length<=(revision18||revision19||revision20||revision21?16:revision16||revision17?13:10) && rows[i].primary.every(k=>pools[i].includes(k)))
      if (exact(s,before) && !exact(s,after)) lost.push(s.doc)
      if (exact(s,before) && !before.sources.every(k=>after.sources.includes(k))) changedSources.push(s.doc)
      if (!exact(s,before) && exact(s,after)) gained.push(s.doc)
      if (revision16 || revision18) assert(pools[i].length<=baseline[i].pool.length+3 && new Set(pools[i]).size===pools[i].length)
      if (revision18 || revision16 || revision9 || revision11) assert.deepEqual(pools[i].slice(0,baseline[i].pool.length),baseline[i].pool)
      if ((revision3 || revision4 || revision5 || revision6 || fixedRetrieval || revision9 || revision11 || revision16 || revision18) && !s.missing) {
        if (before.sources.length && !after.sources.length) lostCoverage.push(s.doc)
        const inPrimary=rows[i].primary.some(k=>s.gold.some(g=>Array.from(s.paragraphs[k]).slice(0,1200).join('').includes(g)))
        if (!inPrimary && !exact(s,before) && exact(s,after)) targetGains.push(s.doc)
        if ((revision4 || revision5 || revision6 || fixedRetrieval) && baseline[i].pool.some(k=>s.gold.some(g=>s.paragraphs[k].slice(0,1200).includes(g)))) {
          assert.ok(pools[i].some(k=>s.gold.some(g=>s.paragraphs[k].slice(0,1200).includes(g))),'Lost retrieved reference '+s.doc)
        }
      }
      if (s.missing && !before.sources.length && after.sources.length) newAccepts.push(s.doc)
    }
    console.log({gained,lost,newAccepts,changedSources})
    if (lost.length || newAccepts.length || changedSources.length) process.exitCode=1
    if (revision3 || revision4 || revision5 || revision6 || fixedRetrieval || revision9 || revision11 || revision16 || revision18) {
      console.log({lostCoverage,targetGains:targetGains.length})
      if (lostCoverage.length || (revision3 && !prefix && targetGains.length<9)) process.exitCode=1
      if (revision4 && holdout && !blind && !gained.length) process.exitCode=1
    }
  }
  for (const stage of ['draft','strict']) {
    if (rows.every(r=>!r[stage])) continue
    let exact=0,answered=0,abstained=0,falseAccepts=0,errors=0,unanchored=0,blocked=0
    const elapsed=[]
    const review=[]
    for (const [i,item] of selected.entries()) {
      const value=rows[i][stage]
      if (value.error) { errors++; continue }
      if (value.blocked) {
        assert.equal(value.sources.length,0)
        console.log('Provider declined:',item.doc)
        blocked++
        // Never give a provider block credit as an evidence refusal.
        process.exitCode=1
        continue
      }
      elapsed.push(value.ms)
      const returned=value.sources.length>0
      const supported=returned && value.sources.every(k=>pools[i].includes(k) && item.paragraphs[k].includes(value.text))
      if (returned && !supported) unanchored++
      if (item.missing) {
        if (returned) { falseAccepts++; review.push(item.doc) }
        else abstained++
      } else if (returned) {
        answered++
        if (supported && item.gold.includes(normalized(value.text))) exact++
      }
    }
    elapsed.sort((a,b)=>a-b)
    console.log(stage,{exact,answered,abstained,falseAccepts,blocked,errors,unanchored,medianMs:elapsed[Math.floor(elapsed.length/2)]})
    if (stage==='strict') console.log('Review:',review.join(', '))
    if (stage==='strict' && /^(candidate|retest|revision3b?|revision[45789]|revision10|revision11c?|revision1[23456789]|revision2[0123]|revision6b?)-/.test(name) && falseAccepts) process.exitCode=1
    if (errors || unanchored) process.exitCode=1
  }
}
