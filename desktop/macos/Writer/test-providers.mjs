import {strict as assert} from 'node:assert'
import {createServer} from 'node:http'
import {spawn} from 'node:child_process'
import {once} from 'node:events'

let lists = 0, chats = 0
const server = createServer(async (req,res) => {
  res.setHeader('Content-Type','application/json')
  if (req.url === '/api/tags') {
    const models = [{name:'all-minilm:22m'},{name:'hosted',remote_host:'external'},{name:'xyz:cloud'}]
    if (++lists > 1) models.push({name:'private:latest'})
    return res.end(JSON.stringify({models}))
  }
  if (req.url === '/api/v1/models') {
    return res.end(JSON.stringify({models:[
      {type:'embedding',key:'vector',format:'gguf'},
      {type:'llm',key:'remote',format:'gguf',remote_host:'external'},
      {type:'llm',key:'local-mlx',format:'mlx'}
    ]}))
  }
  assert.equal(req.url,'/v1/chat/completions')
  let body = ''
  for await (const chunk of req) body += chunk
  const request = JSON.parse(body)
  assert.equal(request.model,'local-mlx')
  assert.deepEqual(request.response_format.json_schema.schema.required,['text'])
  assert.ok(!body.includes('smith'))
  chats++
  const content = JSON.stringify({text:'The experiments were repeated twice.'})
  res.end(JSON.stringify({choices:[{message:{role:'assistant',content}}]}))
})
server.listen(0,'127.0.0.1')
await once(server,'listening')
try {
  const child = spawn(process.argv[2],['fixtures',String(server.address().port)],{stdio:'inherit'})
  assert.equal((await once(child,'exit'))[0],0)
  assert.equal(chats,1)
} finally { server.close() }
