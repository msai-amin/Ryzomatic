import {strFromU8,strToU8,unzipSync,zipSync} from 'fflate'

export const node=(name,attrs={},children=[],text='')=>({name,attrs,children,text})
const run=child=>node('w:r',{},[child])
const flag=kind=>run(node('w:fldChar',{'w:fldCharType':kind}))
const textRun=text=>run(node('w:t',{'xml:space':'preserve'},[],text))
const identifier=()=>Array.from(crypto.getRandomValues(new Uint8Array(8)),n=>n.toString(16).padStart(2,'0')).join('')
const uriPattern=/^http:\/\/zotero\.org\/(?:users\/(?:local\/[A-Za-z0-9]+|[1-9]\d*)|groups\/[1-9]\d*)\/items\/[A-Z0-9]{8}$/
const bibCode='ADDIN ZOTERO_BIBL {"uncited":[],"omitted":[],"custom":[]} CSL_BIBLIOGRAPHY'

function field(code,display) {
  const result=[flag('begin')]
  for (const chunk of (' '+code+' ').match(/.{1,220}/gu)) {
    result.push(run(node('w:instrText',{'xml:space':'preserve'},[],chunk)))
  }
  result.push(flag('separate'))
  for (const [i,line] of display.split('\n').entries()) {
    if (i) result.push(run(node('w:br')))
    result.push(textRun(line))
  }
  return [...result,flag('end')]
}

function citation(p,prior) {
  if (!uriPattern.test(p.uri) || !p.tag || !p.display?.trim()) throw Error('Zotero item identity or citation missing.')
  const id=prior?.citationItems[0].id ?? p.uri
  const itemData={id,type:p.kind,title:p.title,'citation-key':p.tag,
    author:p.authors?.map(a=>({family:a.last,given:a.first})),
    issued:/^\d{4}$/.test(p.year)?{'date-parts':[[Number(p.year)]]}:undefined,
    'container-title':p.journal,publisher:p.publisher,volume:p.volume,issue:p.issue,page:p.pages,DOI:p.doi,URL:p.url}
  const data={citationID:prior?.citationID || identifier(),
    properties:{formattedCitation:p.display,plainCitation:p.display,noteIndex:0},
    citationItems:[{id,uris:[p.uri],itemData}],
    schema:'https://github.com/citation-style-language/schema/raw/master/csl-citation.json'}
  return field('ADDIN ZOTERO_ITEM CSL_CITATION '+JSON.stringify(data),p.display)
}

function decode(code) {
  const match=/^\s*ADDIN\s+ZOTERO_ITEM\s+CSL_CITATION\s+(\{[\s\S]*\})/.exec(code)
  if (!match) return
  try {
    const data=JSON.parse(match[1])
    if (data.citationID && data.citationItems?.length) return data
  } catch { /* Keep unknown external fields untouched. */ }
}

export function* descendants(root,name) {
  if (root.name===name) yield root
  else for (const c of root.children) yield* descendants(c,name)
}

// Word may split one ADDIN instruction across many runs, even inside JSON.
export function* complexFields(paragraph) {
  let start,code='',depth=0
  for (const [i,run] of paragraph.children.entries()) {
    if (run.name!=='w:r') continue
    for (const part of run.children) {
      if (part.name==='w:instrText' && depth===1) code+=part.text
      if (part.name!=='w:fldChar') continue
      const kind=part.attrs['w:fldCharType']
      if (kind==='begin' && depth++===0) {start=i;code=''}
      if (kind==='end' && depth && --depth===0) {
        yield {start,end:i,code,data:decode(code),bibliography:/^\s*ADDIN\s+ZOTERO_BIBL\b/.test(code)}
      }
    }
  }
}

function linked(api) {
  const fields=[]
  for (const paragraph of descendants(api.document.editableRoots()[0],'w:p')) {
    for (const f of complexFields(paragraph)) {
      if (f.data || f.bibliography) fields.push({...f,paragraph})
    }
  }
  return fields
}
export function zoteroURIs(api) {
  return [...new Set(linked(api).flatMap(f=>f.data?.citationItems.map(i=>i.uris?.[0]).filter(Boolean)||[]))]
}
export function insertZotero(api,p) {
  return api.writerInsert(citation(p))
}
export function insertBibliography(api,text) {
  if (!text?.trim() || !zoteroURIs(api).length) throw Error('Insert a linked Zotero citation first.')
  if (linked(api).some(f=>f.bibliography)) throw Error('Use Refresh Zotero fields to update the existing bibliography.')
  return api.writerInsert(field(bibCode,text))
}
export function refreshZotero(api,{records,bibliography}) {
  const byURI=new Map(records.map(p=>[p.uri,p]))
  const changes=linked(api).map(f=>{
    const {data,paragraph,start,end}=f
    const replace=nodes=>()=>paragraph.children.splice(start,end-start+1,...nodes)
    if (f.bibliography && f.code.trim()===bibCode && bibliography?.trim()) return replace(field(bibCode,bibliography))
    const item=data?.citationItems[0]
    const record=byURI.get(item?.uris?.[0])
    // Never flatten plugin-managed multi-item fields or manual changes.
    if (!record || data.citationItems.length!==1 || data.properties?.custom ||
        Object.keys(item).some(k=>!['id','uris','itemData'].includes(k)) ||
        !/^[a-f0-9]{16}$/.test(data.citationID)) {
      throw Error('Complex, external or unresolved field. Refresh this document in Word with Zotero.')
    }
    const cached=paragraph.children.slice(start,end+1).flatMap(r=>[...descendants(r,'w:t')].map(t=>t.text)).join('')
    if (cached!==data.properties.plainCitation) throw Error('A citation was edited manually. Review in Zotero.')
    return replace(citation(record,data))
  })
  if (!changes.length) throw Error('No linked citations to update.')
  return api.writerCommit(()=>changes.reverse().forEach(change=>change()))
}

// Zotero for Word stores its document settings as numbered custom properties.
// Preserve an existing style and all unrelated properties on re-import.
export function preferences(bytes,session) {
  const files=unzipSync(bytes)
  const custom='docProps/custom.xml'
  const vt='http://schemas.openxmlformats.org/officeDocument/2006/docPropsVTypes'
  const props='http://schemas.openxmlformats.org/officeDocument/2006/custom-properties'
  const read=(path,fallback)=>{
    const xml=new DOMParser().parseFromString(files[path]?strFromU8(files[path]):fallback,'application/xml')
    if (xml.querySelector('parsererror')) throw Error('Unreadable DOCX properties.')
    return xml.documentElement
  }
  const write=(name,root)=>{files[name]=strToU8(new XMLSerializer().serializeToString(root))}
  const add=(parent,tag,attrs,ns=parent.namespaceURI)=>{
    const elem=parent.ownerDocument.createElementNS(ns,tag)
    for (const [k,v] of Object.entries(attrs)) elem.setAttribute(k,String(v))
    parent.appendChild(elem)
    return elem
  }
  const root=read(custom,'<Properties xmlns="'+props+'" xmlns:vt="'+vt+'"/>')
  const existing=[...root.children]
  if (existing.some(e=>e.getAttribute('name')==='ZOTERO_PREF_1')) return bytes
  let pid=existing.reduce((max,e)=>Math.max(max,Number(e.getAttribute('pid'))||0),1)
  const data='<data data-version="3" zotero-version="7.0"><session id="'+session+'"/>'+
    '<style id="http://www.zotero.org/styles/apa" locale="en-US" hasBibliography="1" bibliographyStyleHasBeenSet="1"/>'+
    '<prefs><pref name="fieldType" value="Field"/><pref name="noteType" value="0"/></prefs></data>'
  for (const [n,chunk] of data.match(/.{1,255}/g).entries()) {
    const prop=add(root,'property',{fmtid:'{D5CDD505-2E9C-101B-9397-08002B2CF9AE}',pid:++pid,name:'ZOTERO_PREF_'+(n+1)})
    add(prop,'vt:lpwstr',{},vt).textContent=chunk
  }
  const rels=read('_rels/.rels')
  const types=read('[Content_Types].xml')
  const Type='http://schemas.openxmlformats.org/officeDocument/2006/relationships/custom-properties'
  if (![...rels.children].some(e=>e.getAttribute('Type')===Type)) {
    add(rels,'Relationship',{Id:'rIdWriter'+session,Type,Target:custom})
    write('_rels/.rels',rels)
  }
  if (![...types.children].some(e=>e.getAttribute('PartName')==='/'+custom)) {
    add(types,'Override',{PartName:'/'+custom,ContentType:'application/vnd.openxmlformats-officedocument.custom-properties+xml'})
    write('[Content_Types].xml',types)
  }
  write(custom,root)
  return zipSync(files,{level:4})
}
