import assert from 'node:assert/strict'
import {execFileSync,spawn} from 'node:child_process'
import {mkdtempSync,mkdirSync,rmSync,cpSync,symlinkSync} from 'node:fs'
import {tmpdir} from 'node:os'
import {join,resolve} from 'node:path'
import {createServer} from 'node:net'
import {once} from 'node:events'
import {setTimeout as sleep} from 'node:timers/promises'

const edition=process.argv[2]
assert.ok(['Standard','Research-Pro'].includes(edition))
const frozen=process.argv.includes('--r48')
if (frozen) assert.equal(edition,'Research-Pro')
const build28=frozen||process.argv.includes('--build28')
const tag=frozen?'b28-r48':build28?'b28':'rc2'
const image=resolve('.build/Ryzomatic-0.10.0-'+edition+'-arm64-offline-'+tag+'.dmg')
const home=mkdtempSync(join(tmpdir(),'writer-test-'))
const mount=join(home,'image')
const root=join(mount,'Ryzomatic '+edition.replace('-',' ')+'.app/Contents/Resources/Offline')
const sandbox='/usr/bin/sandbox-exec'
const isolated='(version 1)(allow default)(deny network*)'
const local=isolated+'(allow network-bind network-inbound (local ip "localhost:*"))(allow network-inbound network-outbound (remote ip "localhost:*"))'

function citations() {
  const call=request=>JSON.parse(execFileSync(sandbox,['-p',isolated,join(root,'Piper/runtime/bin/python'),
    '-IB',join(root,'citations.py')],{input:JSON.stringify(request),timeout:120000}))
  const records=call({format:'zotero',text:JSON.stringify([
    {key:'EXAMPLE1',data:{itemType:'journalArticle',title:'Measurement uncertainty',citationKey:'smith2020',
      date:'2020',publicationTitle:'Example',creators:[{firstName:'Jane',lastName:'Smith'}]}},
    {key:'EXAMPLE2',data:{itemType:'attachment',title:'Do not import'}}])})
  assert.equal(records.length,1)
  assert.equal(records[0].zotero,'EXAMPLE1')
  assert.equal(records[0].key,'smith2020')
  for (const format of ['apa','modern-language-association','chicago-author-date','ieee']) {
    const output=call({format,records})
    assert.match(output.text,/Smith/)
    assert.ok(output.inline)
  }
  console.log(edition,'PASS offline Zotero fixture and four CSL renderers')
}

async function proofread() {
  // As in the app, provide writable manifests, without copying gigabytes
  // of immutable model blobs or ever using a user's Ollama installation.
  const cache=join(home,'models')
  cpSync(join(root,'models/manifests'),join(cache,'manifests'),{recursive:true})
  symlinkSync(join(root,'models/blobs'),join(cache,'blobs'))
  const probe=createServer()
  probe.listen(0,'127.0.0.1')
  await once(probe,'listening')
  const host='127.0.0.1:'+probe.address().port
  await new Promise(resolve=>probe.close(resolve))
  const child=spawn(sandbox,['-p',local,join(root,'Ollama/ollama'),'serve'],{
    cwd:home,stdio:['ignore','ignore','pipe'],env:{
      HOME:home,TMPDIR:home,PATH:'/usr/bin:/bin',OLLAMA_HOST:host,OLLAMA_MODELS:cache,
      OLLAMA_NO_CLOUD:'1',OLLAMA_NOPRUNE:'1',OLLAMA_CONTEXT_LENGTH:'8192',
      OLLAMA_KEEP_ALIVE:process.argv.includes('--compare')?'3m':'0',OLLAMA_NUM_PARALLEL:'1'
    }})
  let log=''
  child.stderr.on('data',chunk=>{ log=(log+chunk).slice(-1000) })
  const exit=once(child,'exit')
  try {
    let models,lastError=''
    const until=Date.now()+60000
    while (Date.now()<until && child.exitCode===null) {
      await sleep(150)
      try {
        const tags=await fetch('http://'+host+'/api/tags',{signal:AbortSignal.timeout(12000)})
        if (tags.ok) {models=(await tags.json()).models;break}
        lastError=tags.status+' '+await tags.text()
      } catch(e) {lastError=String(e.cause||e)}
    }
    const model='llama3.2:1b'
    assert.ok(models?.some(m=>m.name===model),'Local model not ready: '+(models?.map(m=>m.name)??lastError))
    if (edition==='Research-Pro') assert.ok(models.some(m=>m.name==='qwen3:8b'))
    if (process.argv.includes('--compare')) {
      for (const name of (edition==='Standard'?[model]:[model,'qwen3:8b'])) {
        // Drain server logs while inference runs; blocking here can fill its pipe.
        const check=spawn(resolve('Writer/evaluation/compare'),[host.split(':')[1],name],{stdio:'inherit',timeout:600000})
        const [status]=await once(check,'exit')
        assert.equal(status,0,name+' comparison failed')
      }
      return
    }
    const helper=resolve('Writer/evaluation/projects')
    for (const name of (edition==='Standard'?[model]:[model,'qwen3:8b'])) {
      const request=JSON.parse(execFileSync(helper,['--request',name]))
      const response=await fetch('http://'+host+'/api/chat',{method:'POST',signal:AbortSignal.timeout(135000),
        headers:{'content-type':'application/json'},body:JSON.stringify({...request,keep_alive:0})})
      const result=await response.json()
      assert.ok(response.ok,result.error)
      const text=execFileSync(helper,['--review'],{input:result.message.content,encoding:'utf8'}).trim()
      console.log(edition,name,'reviewed:',text)
      assert.equal(text,'The experiments were repeated twice [@smith2020, p. 2].')
    }
  } catch(e) {
    console.error(log)
    throw e
  } finally {
    if (child.exitCode===null) child.kill('SIGTERM')
    const stop=setTimeout(()=>child.kill('SIGKILL'),5000)
    await exit
    clearTimeout(stop)
  }
}

mkdirSync(mount)
let attached=false
try {
  execFileSync('hdiutil',['attach',image,'-readonly','-nobrowse','-mountpoint',mount])
  attached=true
  const version=execFileSync('/usr/libexec/PlistBuddy',['-c','Print CFBundleVersion',join(root,'../../Info.plist')],{encoding:'utf8'})
  assert.equal(version.trim(),build28?'28':'27')
  if (frozen) {
    const app=join(root,'../../..')
    const hash=execFileSync('shasum',['-a','256',join(root,'../../MacOS/Ryzomatic')],{encoding:'utf8'})
    assert.equal(hash.split(' ')[0],'746d41ff01aa9260725b46200dd3b400f6c0e9dafe6d22181b1f2f49a4562287')
    // The visual suite also verifies the mounted app's signature before rendering.
    if (process.argv.includes('--visual')) {
      execFileSync('bash',['test-visual-bundle.sh',app,'.build/r48-visual'],{stdio:'inherit'})
    } else {
      execFileSync('codesign',['--verify','--strict',app])
    }
  }
  citations()
  await proofread()
} catch(e) {
  console.error(e.message)
  process.exitCode=1
} finally {
  for (let n=0;attached;n++) {
    try {
      execFileSync('hdiutil',['detach',mount],{stdio:'pipe'})
      attached=false
    } catch(e) {
      if (e.status!==16 || n>=6) throw e
      await sleep(2000)
    }
  }
  rmSync(home,{recursive:true,force:true})
}
