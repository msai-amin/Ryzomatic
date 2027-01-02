import { build } from 'esbuild'
import { mkdirSync, readFileSync, writeFileSync, copyFileSync, existsSync } from 'node:fs'

const evaluate = process.argv.includes('--evaluate')
const out = evaluate ? 'evaluation' : 'dist'
// 0.3.11 marks the editor inert during long-document background layout,
// dropping keystrokes. Keep keyboard focus while the built-in dirty-layout
// pass catches up. Pointer edits must still wait for fresh coordinates.
const keepInput = {
  name:'writer-long-document-input',
  setup(builder) {
    let patched = 0
    builder.onLoad({filter:/\/wordinweb\/dist\/chunk-.*\.js$/}, ({path})=>{
      const text=readFileSync(path,'utf8')
      const expected='container.inert = pending;'
      if (!text.includes(expected)) return
      patched++
      // Use the engine's normal caret split and history for structured OOXML.
      // These two host-only operations are not exposed to imported documents.
      const anchor='          insertField: (instruction, cachedResult) => {'
      if (text.split(anchor).length!==2) throw Error('Review the WordInWeb insertion API')
      const extension = [
        '          writerPosition: () => ({',
        '            segments: editor?.getSelectionSegments().filter(s=>s.t) ?? [],',
        '            caret: insertionTarget(),',
        '          }),',
        '          writerFormat: (name) => editor?.hostFormat(name),',
        '          writerInsert: (nodes) => {',
        '            const target = insertionTarget();',
        '            if (!target || api.editBlockReason("content")) return false;',
        '            history.checkpoint();',
        '            if (!insertElementsAt(doc,target.t,target.offset,nodes)) return false;',
        '            pages = rerender(doc); return true;',
        '          },',
        '          writerCommit: (apply) => {',
        '            if (api.documentProtection() || api.editBlockReason("content")) return false;',
        '            history.checkpoint(); apply(); doc.refresh();',
        '            pages = rerender(doc); return true;',
        '          },',
        anchor
      ].join('\n')
      // Extend the editor's own selection menu, including clicks on a blank
      // page. Never infer a selection from the browser's visual text layer.
      const start=text.indexOf('    this.onContextMenu = (event) => {')
      const end=text.indexOf('      this.textContextMenu = menu;',start)
      const original=text.slice(start,end)
      const hook='      const clipboard = navigator.clipboard;'
      const bullets=original.indexOf('      item2("Bulleted list"')
      const select=original.indexOf('      item2("Select all"')
      if (start<0 || end<start || original.split(hook).length!==2 || bullets<0 || select<bullets ||
          !original.includes('this.selectWordAt(caret);')) throw Error('Review the WordInWeb context menu API')
      const context=original
        .replace("if (!target?.closest('[data-dxw-item-kind=\"text\"]')) return;",
          'if (!target?.closest(".dxw-page") || target.closest("input,textarea,button")) return;')
        .replace('if (!caret || this.regionOf(caret.t) === "hf" !== this.inHeaderFooter) return;',
          'if (caret && this.regionOf(caret.t) === "hf" !== this.inHeaderFooter) return;')
        .replace('if (!this.hasSelection()) {','if (caret && !this.hasSelection()) {')
        .replace('this.selectWordAt(caret);','if (target.closest(\'[data-dxw-item-kind="text"]\')) this.selectWordAt(caret);')
        .replace(hook,'      window.writerMenu?.(item2, separator, selectedText);\n'+hook)
      return {contents:text.replace(original,()=>context).replace(expected,'container.style.pointerEvents = pending ? "none" : "";')
        .replace(anchor,extension),loader:'js'}
    })
    builder.onEnd(()=>{if (patched!==1) throw Error('Re-evaluate long-document input against this WordInWeb release.')})
  }
}
mkdirSync(out, { recursive: true })
for (const name of evaluate ? ['wordinweb', 'folio'] : ['writer']) {
  const {metafile} = await build({
    plugins: evaluate ? [] : [keepInput],
    entryPoints: [evaluate ? 'probe.jsx' : 'writer.jsx'],
    outfile: out + '/' + name + '.js', bundle: true, minify: true, metafile: true,
    target: 'safari17', jsx: 'automatic', loader: {'.woff2':'dataurl','.woff':'dataurl','.ttf':'dataurl'},
    define: {'process.env.NODE_ENV':'"production"', ENGINE: JSON.stringify(name)},
  })
  writeFileSync(out+'/'+name+'.html', '<!doctype html><html lang="en"><meta charset="utf-8">'+
    '<meta http-equiv="Content-Security-Policy" content="default-src \'none\'; script-src \'self\'; style-src \'self\' \'unsafe-inline\'; font-src \'self\' data:; img-src blob: data:; worker-src blob:">'+
    (existsSync(out+'/'+name+'.css') ? '<link rel="stylesheet" href="'+name+'.css">' : '')+
    '<body style="margin:0"><main id="root"></main><script src="'+name+'.js"></script></body></html>')
  if (!evaluate) {
    const packages = new Set(Object.keys(metafile.inputs).map(p => p.match(/^node_modules\/((?:@[^/]+\/)?[^/]+)/)?.[1]).filter(Boolean))
    for (const p of packages) {
      const f = ['LICENSE','LICENSE.md','LICENSE.txt','LICENCE','LICENSE-MIT'].find(f=>existsSync('node_modules/'+p+'/'+f))
      if (!f) throw Error('Missing license: '+p)
      copyFileSync('node_modules/'+p+'/'+f,out+'/'+p.replace('/','-')+'-LICENSE.txt')
    }
  }
}
