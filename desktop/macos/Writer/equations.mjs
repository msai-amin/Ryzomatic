import {latexToOmml} from '@quirekit/math-omml'

// Only admit codec-generated math and run properties, never a raw XML string.
function element(node) {
  if (!['m','w'].includes(node.prefix)) throw Error('Invalid equation element.')
  return {
    name:node.nodeName,
    attrs:Object.fromEntries([...node.attributes].map(a=>[a.name,a.value])),
    text:node.children.length ? '' : node.textContent,
    children:[...node.children].map(element)
  }
}

export function equation(api,source) {
  const input=source.trim()
  if (!input || input.length>8192) throw Error('Enter an equation of up to 8192 characters.')
  if (!/[\\{}$]/.test(input)) return api.insertEquation(input)
  const tex=input.replace(/^\$\$([\s\S]+)\$\$$|^\$([^$]+)\$$|^\\\[([\s\S]+)\\\]$|^\\\(([\s\S]+)\\\)$/,
    (_,a,b,c,d)=>a||b||c||d)
  const result=latexToOmml(tex,{display:false})
  if (!result.ok) throw Error('LaTeX: '+result.diagnostic.message)
  if (result.losses.length) throw Error('This formula needs manual review: '+result.losses.join(', '))
  const math=new DOMParser().parseFromString(result.xml,'application/xml').documentElement
  if (math.nodeName!=='m:oMath') throw Error('Cannot produce an editable Word equation.')
  return api.writerInsert([element(math)])
}
