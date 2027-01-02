import {diffWordsWithSpace} from 'diff'
import {descendants,complexFields,node} from './fields.mjs'

function fieldText(code,data,fallback) {
  if (data) {
    const items=data.citationItems.map(i=>{
      const key=i.itemData?.['citation-key']
      return key ? '[@'+key+(i.locator && (!i.label || i.label==='page')?', p. '+i.locator:'')+']' : ''
    })
    if (items.every(Boolean)) return items.join(' ')
  }
  const match=/^\s*CITATION\s+([^\s\\]+)/i.exec(code||'')
  return match?'[@'+match[1]+']':fallback
}
function visible(n) {
  if (n.name==='w:del' || n.name==='w:moveFrom') return ''
  if (n.name==='w:t'||n.name==='m:t') return n.text
  if (n.name==='w:tab') return '\t'
  if (n.name==='w:br') return '\n'
  const text=n.children.map(visible).join('')
  if (n.name==='w:fldSimple') return fieldText(n.attrs['w:instr'],null,text)
  return text
}
function paragraph(p) {
  const spans=[]
  const fields=new Map([...complexFields(p)].map(f=>[f.start,f]))
  let text=''
  for (let i=0;i<p.children.length;i++) {
    const f=fields.get(i)
    if (f) {
      if (!f.bibliography) text+=fieldText(f.code,f.data,p.children.slice(i,f.end+1).map(visible).join(''))
      i=f.end
      continue
    }
    const run=p.children[i]
    const value=visible(run)
    if (run.name==='w:r' && value && run.children.every(n=>['w:rPr','w:t'].includes(n.name)) &&
        run.children.filter(n=>n.name==='w:t').length===1) {
      spans.push({index:i,start:text.length,end:text.length+value.length,value,run,t:run.children.find(n=>n.name==='w:t')})
    }
    text+=value
  }
  const style=p.children.find(n=>n.name==='w:pPr')?.children.find(n=>n.name==='w:pStyle')?.attrs['w:val']||''
  const heading=/^(?:heading|title)\s*(\d?)/i.exec(style)
  const line=style==='Bibliography'?'':heading?'#'.repeat(Number(heading[1])||1)+' '+text:text
  return {p,text,spans,line,linked:fields.size>0}
}
export function documentText(api) {
  const rows=[...descendants(api.document.editableRoots()[0],'w:p')].map(paragraph)
  if (!rows.length) throw Error('Unreadable DOCX body.')
  return {text:rows.map(r=>r.line).join('\n'),fields:rows.some(r=>r.linked)}
}

// WordInWeb paints a virtual selection. DOM selection is not the DOCX range.
export function revisionTarget(api) {
  const {segments,caret}=api.writerPosition()
  const reference=segments[0]?.t ?? caret?.t
  if (!reference) return null
  const root=api.document.editableRoots()[0]
  for (const p of descendants(root,'w:p')) {
    const row=paragraph(p)
    if (!row.spans.some(span=>span.t===reference)) continue
    let start=0,end=row.text.length
    if (segments.length) {
      const ranges=segments.map(s=>{
        const span=row.spans.find(r=>r.t===s.t)
        if (!span) throw Error('Choose text in one paragraph, without protected fields or pending revisions.')
        return [span.start+s.start,span.start+s.end]
      })
      start=Math.min(...ranges.map(r=>r[0]))
      end=Math.max(...ranges.map(r=>r[1]))
    }
    const value=row.text.slice(start,end)
    start+=value.length-value.trimStart().length
    const old=value.trim()
    if (!old) return null
    if (old.length>4800 || /[\r\n\t]/.test(old)) throw Error('Choose a shorter passage within one paragraph.')
    return {p,start,old,original:row.text,kind:segments.length?'Selection':'Paragraph'}
  }
  if (segments.length) throw Error('Choose editable text outside fields and pending revisions.')
  return null
}

// Build the entire revision plan first. Never apply a partial edit across
// citation results, hyperlinks, existing revisions or mixed-format runs.
export function revise(api,old,value,target) {
  const markers=s=>JSON.stringify(s.match(/\[@[^\]]+\]/g)||[])
  if (!old || !value.trim() || /[\r\n\t]/.test(old+value) || Math.max(old.length,value.length)>9600 ||
      markers(old)!==markers(value) || /^(?:#+\s|[-*]\s|[0-9]+\.\s)/.test(value)!==/^(?:#+\s|[-*]\s|[0-9]+\.\s)/.test(old)) {
    throw Error('Preserve the original paragraph, list structure and citation markers.')
  }
  if (old===value) return true
  const root=api.document.editableRoots()[0]
  const matches=[...descendants(root,'w:p')].filter(p=>!target||p===target.p)
    .map(paragraph).filter(r=>r.text.includes(old))
  const row=matches[0]
  if (target && (!row || row.text!==target.original || target.old!==old || !row.text.startsWith(old,target.start))) {
    throw Error('That passage has changed. Select it again to review a new suggestion.')
  }
  if (matches.length!==1 || (!target && row.text.indexOf(old)!==row.text.lastIndexOf(old))) {
    throw Error('Choose a unique, unchanged passage.')
  }
  const edits=new Map()
  const diff=diffWordsWithSpace(old,value,{maxEditLength:2000})
  if (!diff) throw Error('Please review this large change in shorter passages.')
  let at=target?.start ?? row.text.indexOf(old)
  for (let i=0;i<diff.length;i++) {
    const d=diff[i]
    if (!d.added && !d.removed) {at+=d.value.length;continue}
    const end=at+(d.removed?d.value.length:0)
    const add=d.added?d.value:diff[i+1]?.added?diff[++i].value:''
    const span=row.spans.find(s=>s.start<=at && end<=s.end)
    if (!span) throw Error('This change crosses formatting or a protected field. Revise a smaller passage.')
    if (!edits.has(span)) edits.set(span,[])
    edits.get(span).push({start:at-span.start,end:end-span.start,add})
    at=end
  }
  let id=0
  for (const type of ['w:ins','w:del']) for (const item of descendants(root,type)) {
    id=Math.max(id,Number(item.attrs['w:id'])||0)
  }
  const date=new Date().toISOString()
  const changes=[]
  for (const [span,parts] of edits) {
    const result=[]
    let pos=0
    const append=(s,type)=>{
      if (!s) return
      const run=structuredClone(span.run)
      const t=run.children.find(n=>n.name==='w:t')
      t.attrs['xml:space']='preserve'
      t.text=s
      if (type==='w:del') t.name='w:delText'
      result.push(type?node(type,{'w:id':String(++id),'w:author':'Local assistant','w:date':date},[run]):run)
    }
    for (const part of parts) {
      append(span.value.slice(pos,part.start))
      append(span.value.slice(part.start,part.end),'w:del')
      append(part.add,'w:ins')
      pos=part.end
    }
    append(span.value.slice(pos))
    changes.push({index:span.index,result})
  }
  return api.writerCommit(()=>{
    for (const {index,result} of changes.reverse()) row.p.children.splice(index,1,...result)
  })
}
