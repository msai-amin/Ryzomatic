import {chromium} from 'playwright-core'
import {Document, Packer, Paragraph, Table, TableRow, TableCell, Math as Equation, MathRun, SimpleField} from 'docx'
import {statSync} from 'node:fs'
import {pathToFileURL} from 'node:url'

export async function fixture(count,dense=false) {
  const body = dense ? '. '+'Measurements were independently checked against the archived source and all disagreements were recorded. '.repeat(11) : ''
  const children = Array.from({length:count},(_,i)=>new Paragraph({text:'Chapter '+(i+1)+body, pageBreakBefore:i>0}))
  children.splice(1,0,new Paragraph({children:[new SimpleField('ADDIN ZOTERO_ITEM CSL_CITATION {}','(Fixture)'),
    new Equation({children:[new MathRun('x + y')]})]}),
    new Table({rows:[new TableRow({children:[new TableCell({children:[new Paragraph('Results')]})]})]}))
  return Packer.toBase64String(new Document({sections:[{children}]}))
}

export const launch = () => chromium.launch({executablePath:'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'})
if (process.argv[1] && pathToFileURL(process.argv[1]).href === import.meta.url) {
  const browser = await launch()
  try {
    for (const count of [1,300]) for (const engine of ['wordinweb','folio']) {
      const page = await browser.newPage({offline:true})
      page.on('pageerror',e=>console.error(engine,e.message.slice(0,180)))
      const path = 'evaluation/'+engine
      const input = await fixture(count)
      try {
        await page.goto(pathToFileURL(path+'.html').href)
        const start = Date.now()
        await page.evaluate(b=>window.openFixture(b), input)
        await page.getByText('Chapter').first().click({timeout:20000})
        await page.keyboard.press('Home')
        const elapsed = Date.now()-start
        await page.keyboard.type('WRITERTEST')
        await page.waitForTimeout(400)
        const result = await page.evaluate(()=>window.inspectSave())
        console.log(engine,count,'bundle',statSync(path+'.js').size,'readyMs',elapsed,JSON.stringify(result))
      } catch(e) {
        console.log(engine,count,e.message.slice(0,210),await page.evaluate(()=>[window.failure,document.body.innerText.slice(0,200)]))
      } finally { await page.close() }
    }
  } finally { await browser.close() }
}
