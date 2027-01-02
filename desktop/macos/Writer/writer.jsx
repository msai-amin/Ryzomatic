import React, {useState} from 'react'
import {createRoot} from 'react-dom/client'
import {DocxView, DocxToolbar} from 'wordinweb'
import {Document, Paragraph, HeadingLevel, Packer} from 'docx'
import {equation} from './equations.mjs'
import {node,insertZotero,insertBibliography,preferences,refreshZotero,zoteroURIs} from './fields.mjs'
import {documentText,revise,revisionTarget} from './revisions.mjs'
import {Sigma, RefreshCw, BookOpen, ZoomIn, ZoomOut, Check, X} from 'lucide-react'
import './writer.css'

const root = createRoot(document.querySelector('#root'))
const send = data => window.webkit?.messageHandlers?.writer?.postMessage(data)
const status = error => send({error:String(error.message || error)})
const templates = {
  Journal:['Abstract','Introduction','Methods','Results','Discussion','Conclusions'],
  Thesis:['Abstract','Introduction','Literature review','Methodology','Results','Discussion','Conclusion'],
  Dissertation:['Abstract','Acknowledgments','Introduction','Theoretical framework','Research design','Findings','Implications','Appendices']
}
let api, timer, generation = 0, lastBytes
const encode = bytes => {
  let binary = ''
  for (let i=0;i<bytes.length;i+=32768) binary+=String.fromCharCode(...bytes.subarray(i,i+32768))
  return btoa(binary)
}

let session, target, ticket=0
async function manuscript(text,template,title) {
  const chapters = templates[template]
  const children = chapters
    ? [new Paragraph({text:title,heading:HeadingLevel.TITLE}),...chapters.flatMap((text,i)=>[
        new Paragraph({text,heading:HeadingLevel.HEADING_1,pageBreakBefore:i>0 && template!=='Journal'}),
        new Paragraph('')])]
    : text.split('\n').map(line=>{
        const heading = /^(#{1,6}) (.*)/.exec(line)
        return heading ? new Paragraph({text:heading[2],heading:HeadingLevel['HEADING_'+heading[1].length]})
          : new Paragraph(line)
      })
  return new Uint8Array(await Packer.toArrayBuffer(new Document({sections:[{children}]})))
}

function save(force=false) {
  clearTimeout(timer)
  if (!api) throw Error('Writer is not ready.')
  const state=documentText(api)
  let bytes=api.save()
  if (state.fields && zoteroURIs(api).length) bytes=preferences(bytes,session)
  if (bytes.length>24*1024*1024) throw Error('This file exceeds the 24 MiB project limit. Export a copy before closing.')
  if (!force && lastBytes?.length===bytes.length && bytes.every((x,i)=>x===lastBytes[i])) return
  const snapshot = {base64:encode(bytes),text:state.text,pages:api.pageCount(),revisions:api.revisionCount()}
  lastBytes=bytes
  if (force) return snapshot
  send(snapshot)
}
function schedule() {
  if (!api) return
  clearTimeout(timer)
  timer=setTimeout(()=>{try {save()} catch(e) {status(e)}},450)
}
for (const event of ['input','keyup','pointerup','paste','cut','drop','change','compositionend']) {
  document.addEventListener(event,schedule,true)
}
function act(action) {
  if (!api || action()===false) throw Error('Place the cursor in editable text and try again.')
  schedule()
  return true
}
function Page({source,token}) {
  const [view,setView]=useState(null)
  const [zoom,setZoom]=useState(null)
  const [formula,setFormula]=useState(null)
  const run=fn=>{try {act(fn)} catch(e){status(e)}}
  React.useEffect(()=>{
    if (!view) return
    window.writerMenu=(item,separator,text)=>{
      if (generation!==token) return
      const invalid=!text.trim() || text.length>4800 || /[\r\n]/.test(text)
      item('Revise Selection\u2026','',invalid,()=>send({reviseSelection:text}))
      separator()
      item('Insert Equation\u2026','',false,()=>setFormula(''))
      item('Insert Bibliography','',false,()=>run(()=>view.insertBibliography()))
      item('Refresh Fields','',false,()=>run(()=>view.updateFields()))
      separator()
    }
    return ()=>{ delete window.writerMenu }
  },[view,token])
  const tool=(title,icon,action)=><button title={title} aria-label={title} onMouseDown={e=>e.preventDefault()} onClick={action}>{icon}</button>
  return <>
    <header>
      <DocxToolbar api={view} features={{download:false,object:false,media:false,screenshot:false,model3D:false}}
        onSave={()=>{try{send(save(true))}catch(e){status(e)}}}/>
      <section>
        {tool('Equation (linear math or LaTeX)',<Sigma/>,()=>setFormula(''))}
        {tool('Insert bibliography',<BookOpen/>,()=>run(()=>api.insertBibliography()))}
        {tool('Refresh fields',<RefreshCw/>,()=>run(()=>api.updateFields()))}
        <span/>
        {tool('Zoom out',<ZoomOut/>,()=>setZoom(Math.max(.4,(zoom??.9)-.1)))}
        <button onClick={()=>setZoom(null)}>{zoom?Math.round(zoom*100)+'%':'Fit'}</button>
        {tool('Zoom in',<ZoomIn/>,()=>setZoom(Math.min(2,(zoom??.9)+.1)))}
      </section>
      {formula!==null && <form onSubmit={e=>{e.preventDefault();run(()=>{
        if (!equation(api,formula)) return false
        setFormula(null)
      })}}>
        <input aria-label="Equation" autoFocus value={formula} onChange={e=>setFormula(e.target.value)}/>
        <button title="Insert equation"><Check/></button>
        <button title="Cancel" type="button" onClick={()=>setFormula(null)}><X/></button>
      </form>}
    </header>
    <article><DocxView source={source} editable fitWidth={zoom===null} zoom={zoom??1}
      narrowWidth={0} revisions="markup" commentAuthor="Researcher"
      onReady={handle=>{if (generation===token && handle!==api) {
        const body=handle.document.editableRoots()[0].children.find(n=>n.name==='w:body')
        if (body?.children.every(n=>n.name==='w:sectPr')) {
          handle.writerCommit(()=>body.children.unshift(node('w:p',{},[node('w:r',{},[node('w:t')])])))
        }
        api=handle;setView(handle);send({ready:true})
      }}} onError={status}/></article>
  </>
}

window.writer = async (name,p={})=>{
  switch(name) {
    case 'load': {
      const token=++generation
      target=null
      session=crypto.randomUUID().replaceAll('-','').slice(0,16)
      clearTimeout(timer)
      const source=p.base64 ? Uint8Array.from(atob(p.base64),x=>x.charCodeAt(0)) :
        await manuscript(p.text||'',p.template,p.title)
      if (token!==generation) return false
      api=null;lastBytes=null
      root.render(<Page key={token} source={source} token={token}/>)
      return true
    }
    case 'snapshot':return save(true)
    case 'target': {
      target=revisionTarget(api)
      ticket++
      return target?{text:target.old,kind:target.kind,ticket}:{text:''}
    }
    case 'undo':case 'redo':return act(()=>api[name]())
    case 'bold':case 'italic':case 'underline': {
      if (!api.writerPosition().segments.length) throw Error('Select text to format first.')
      return act(()=>api.writerFormat(name))
    }
    case 'print':return api.exportPrintHtml()
    case 'insert':return act(()=>api.insertSymbol(p.text))
    case 'equation':return act(()=>equation(api,p.text))
    case 'zotero':return act(()=>insertZotero(api,p))
    case 'zoteroURIs':return zoteroURIs(api)
    case 'zoteroRefresh':return act(()=>refreshZotero(api,p))
    case 'zoteroBib':return act(()=>insertBibliography(api,p.text))
    case 'cite':return act(()=>{
      const existing=api.listCitationSources().find(s=>s.tag===p.tag)
      if (existing && existing.title!==p.title) throw Error('Citation key belongs to a different reference.')
      if (!existing && !api.createCitationSource(p)) return false
      return api.insertCitation(p.tag)
    })
    case 'bib':return act(()=>api.insertBibliography())
    case 'edit': {
      if (p.ticket!=null && (!target||ticket!==p.ticket)) throw Error('Select the passage again.')
      const ok=act(()=>revise(api,p.old,p.text,p.ticket==null?null:target))
      target=null
      return ok
    }
    default:throw Error('Unknown Writer command')
  }
}
window.addEventListener('error',e=>status(e.error||e.message))
