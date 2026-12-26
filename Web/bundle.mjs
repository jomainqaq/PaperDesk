import { build } from 'esbuild'
import fs from 'node:fs'
import path from 'node:path'
import {fileURLToPath} from 'node:url'
import {fontNotices} from './font-notices.mjs'
process.chdir(path.dirname(fileURLToPath(import.meta.url)))
const out='../Renderer'
const meta=await build({
  entryPoints:['transcript.ts'],bundle:true,format:'iife',platform:'browser',
  outfile:out+'/transcript.js',target:'safari17',charset:'utf8',minify:true,
  define:{'process.env.NODE_ENV':'"production"'},loader:{'.css':'empty'},
  metafile:true,legalComments:'inline',
  plugins:[{name:'orca-webkit',setup(builder){
    // Keep the upstream typesetter and selection markup intact. In WebKit the
    // typesetter is already bundled; the React lazy loader and Orca locale aren't needed.
    builder.onLoad({filter:/chat-markdown-math-rendering\.ts$/},({path})=>{
      const source=fs.readFileSync(path,'utf8')
      const contents=source
        .replace("import { useEffect, useState } from 'react'","")
        .replace("import { translate } from '@/i18n/i18n'","const translate = () => '可横向滚动的公式'")
        .replace(/let loaded:[\s\S]*?(?=\/\/ KaTeX breaks inline)/,'')
        .replace('function rehypeChatMath(', 'export function rehypeChatMath(')
      if(!contents.includes('export function rehypeChatMath(')||contents.includes('useEffect('))throw Error('Check the pinned Orca adapter')
      return {contents,loader:'ts'}
    })
  }}]
})
const fonts='node_modules/katex/dist/fonts'
fs.mkdirSync(out+'/fonts',{recursive:true})
for(const file of fs.readdirSync(fonts))if(file.endsWith('.woff2'))fs.copyFileSync(fonts+'/'+file,out+'/fonts/'+file)
const css=fs.readFileSync('node_modules/katex/dist/katex.min.css','utf8')
    .replace(/,url\([^)]*\.(?:woff|ttf)\)\s*format\([^)]*\)/g,'')
fs.writeFileSync(out+'/katex.min.css',css)
const packages=new Set()
for(const name of Object.keys(meta.metafile.inputs)){
 if(!name.includes('node_modules/'))continue
 let d=path.dirname(name)
 while(d!=='.'){
   if(fs.existsSync(d+'/package.json') && JSON.parse(fs.readFileSync(d+'/package.json')).name){packages.add(d);break}
   d=path.dirname(d)
 }
}
let notices=fs.readFileSync('orca/UPSTREAM.md','utf8')+'\n'+fs.readFileSync('orca/LICENSE','utf8')
notices+='\n\nPaperDesk build adaptation (Web/bundle.mjs): the Orca source subset is kept intact. During bundling the React lazy-loading hook and locale imports are replaced by a local KaTeX typesetter and a Chinese accessibility label for WebKit.\n'
const licenses=fontNotices(out+'/fonts')
fs.writeFileSync(out+'/fonts/OFL.txt',licenses)
notices+='\n\n'+licenses
for(const d of [...packages].sort()){
 const {name,version,license}=JSON.parse(fs.readFileSync(d+'/package.json'))
 const file=fs.readdirSync(d).find(n=>/^licen[cs]e($|\.(txt|md)$)/i.test(n))
 if(!file)throw Error('No bundled license for '+d)
 notices+='\n\n'+name+' '+version+' ('+license+')\n'+fs.readFileSync(d+'/'+file,'utf8')
}
fs.writeFileSync(out+'/THIRD_PARTY_NOTICES.txt',notices)
console.log('Bundled',Object.keys(meta.metafile.inputs).filter(x=>x.startsWith('orca/')).length,'Orca modules and',packages.size,'packages')
