import {createRoot} from 'react-dom/client'
import {unzipSync,strFromU8} from 'fflate'
const root = createRoot(document.querySelector('main'))
window.openFixture = async base64 => {
  const bytes = Uint8Array.from(atob(base64), c=>c.charCodeAt(0))
  if (ENGINE === 'wordinweb') {
    const {DocxView} = await import('wordinweb')
    root.render(<DocxView source={bytes} editable onReady={api=>window.handle=api}
      onError={err=>window.failure=String(err)}/>)
  } else {
    await import('@stll/folio-react/standalone.css')
    const {DocxEditor} = await import('@stll/folio-react')
    const {IntlProvider} = await import('use-intl')
    const {getFolioMessages} = await import('@stll/folio-react/messages')
    root.render(<IntlProvider locale="en" messages={getFolioMessages('en')}>
      <div style={{height:'100vh'}}><DocxEditor documentBuffer={bytes} author="Test"
        ref={api=>window.handle=api}/></div></IntlProvider>)
  }
}
window.inspectSave = async () => {
  const data = await window.handle.save()
  const zip = unzipSync(new Uint8Array(data))
  const xml = strFromU8(zip['word/document.xml'])
  const text = new DOMParser().parseFromString(xml,'application/xml').documentElement.textContent
  return {count: (text.replace('WRITERTEST','').match(/Chapter /g)||[]).length, field:xml.includes('ZOTERO_ITEM'),
    math:xml.includes('oMath'),table:xml.includes('<w:tbl>'), edited:text.includes('WRITERTEST'),
    bytes:data.byteLength, pages:window.handle.pageCount?.()}
}
