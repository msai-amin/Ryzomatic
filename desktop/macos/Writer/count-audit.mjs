// Test the count guard alone. These generated contrasts are not QASPER QA labels.
import {execFileSync} from 'node:child_process'
import {readFileSync} from 'node:fs'
import {createHash} from 'node:crypto'
import {strict as assert} from 'node:assert'
import {fileURLToPath} from 'node:url'
process.chdir(fileURLToPath(new URL('./evaluation/',import.meta.url)))
const sha=s=>createHash('sha256').update(s).digest('hex')
const train='qasper-train-dev.tgz',test='qasper-test.tgz'
assert.equal(sha(readFileSync(train)),'a28fdf966db827bcee3d873107d6b6669864fb7ca8fbf73a192f5e39191bdb5a')
assert.equal(sha(readFileSync(test)),'72a52a41193e2838b8074f80ac074b94f956b84886c36a61c58a7df4171bdd72')
const load=(file,split)=>JSON.parse(execFileSync('tar',['-xOzf',file,'qasper-'+split+'-v0.3.json'],{maxBuffer:180*1024*1024}))
const title=d=>d.title.toLowerCase().replace(/[^\p{L}\p{N}]/gu,'')
const old={...load(test,'test'),...load(train,'dev')}
const titles=new Set(Object.values(old).map(title))
const rows=[]
const docs=Object.entries(load(train,'train')).sort(([a],[b])=>sha(a).localeCompare(sha(b)))
for(const people of [true,false]) {
  const pattern=people
    ? /(?:^|\s)(\d+(?:,\d{3})*) (participants|judges|raters|annotators|workers|speakers)\b/i
    : /(?:^|\s)(\d+(?:,\d{3})*) (examples|sentences|items|questions|documents|images|words|tokens)\b/i
  let count=0
  for(const [id,d] of docs) {
    if(old[id] || !title(d) || titles.has(title(d))) continue
    const text=d.full_text.flatMap(s=>s.paragraphs).join(' ').replace(/\s+/g,' ')
    const hit=pattern.exec(text)
    if(!hit) continue
    titles.add(title(d))
    const [,number,noun]=hit
    rows.push({id,number,noun,wrong:people?'examples':'humans',
      passage:text.slice(Math.max(0,hit.index-120),hit.index+160)})
    if(++count===20) break
  }
  assert.equal(count,20)
}
console.log('Disjoint count controls:',rows.length,sha(JSON.stringify(rows)))
assert.equal(sha(JSON.stringify(rows)),'f798fde962642f4b7aeb8afb87d55de1d9bb03b2e164079f7b3b3c44d44c9dd5')
execFileSync('/usr/bin/sandbox-exec',['-p','(version 1)(allow default)(deny network*)','./compare','--count-audit'],
  {input:JSON.stringify(rows),stdio:['pipe','inherit','inherit']})
