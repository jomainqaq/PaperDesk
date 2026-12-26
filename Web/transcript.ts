import {unified} from 'unified'
import remarkParse from 'remark-parse'
import remarkRehype from 'remark-rehype'
import rehypeStringify from 'rehype-stringify'
import {chatMarkdownRemarkPlugins,commentMarkdownRehypePlugins} from './orca/src/shared/markdown/chat-markdown-pipeline'
import {typesetChatMath} from './orca/src/renderer/src/components/comment-markdown/chat-markdown-math-typeset'
import {rehypeChatMath} from './orca/src/renderer/src/components/comment-markdown/chat-markdown-math-rendering'
import {copyChatMathSelection} from './orca/src/renderer/src/components/comment-markdown/chat-markdown-math-selection'
import hljs from 'highlight.js/lib/common'
import swift from 'highlight.js/lib/languages/swift'
import r from 'highlight.js/lib/languages/r'
import latex from 'highlight.js/lib/languages/latex'
hljs.registerLanguage('swift',swift)
hljs.registerLanguage('r',r)
hljs.registerLanguage('latex',latex)

// Orca's grammar handles delimiter precedence, protected code spans, CJK and GFM.
// Only the sanitized tree and trusted KaTeX output go into the document.
const markdown=unified().use(remarkParse).use(chatMarkdownRemarkPlugins)
 .use(remarkRehype,{allowDangerousHtml:true}).use(commentMarkdownRehypePlugins)
 .use(()=>rehypeChatMath(typesetChatMath,{complete:false})).use(rehypeStringify).freeze()

const main=document.querySelector('#messages')!
document.addEventListener('copy',event=>copyChatMathSelection({
    defaultPrevented:event.defaultPrevented,clipboardData:event.clipboardData,
    currentTarget:main,preventDefault:()=>event.preventDefault()
}))
const el=(tag,cl='',text='')=>{
  const e=document.createElement(tag)
  if(cl)e.className=cl
  if(text)e.textContent=text
  return e
}
function notify(payload){window.webkit?.messageHandlers?.paper?.postMessage(payload)}
function action(label,handler,cl='action'){
  const b=el('button',cl,label)
  b.type='button';b.addEventListener('click',e=>{e.preventDefault();e.stopPropagation();handler(b)})
  return b
}
function copied(b){
 const old=b.textContent
 if(old==='已复制')return
 b.textContent='已复制'
 setTimeout(()=>{b.textContent=old},1100)
}
function addReferences(content) {
 const nodes=[]
 const walk=document.createTreeWalker(content,NodeFilter.SHOW_TEXT)
 while(walk.nextNode()){
   const t=walk.currentNode
   if(t.data.includes('[[')&&!t.parentElement?.closest('pre,code,a,.katex,.katex-error,button'))nodes.push(t)
 }
 for(const node of nodes){
   const value=node.data,frag=document.createDocumentFragment()
   let start=0
   for(const match of value.matchAll(/\[\[([A-Z]):(\d{1,5})\]\]/g)){
     const [raw,letter,page]=match
     frag.append(value.slice(start,match.index))
     const b=action(letter+' · '+page,()=>notify({action:'page',letter,page:Number(page)}),'cite')
     b.title='查看论文 '+letter+' 第 '+page+' 页'
     frag.append(b)
     start=match.index+raw.length
   }
   if(start){frag.append(value.slice(start));node.replaceWith(frag)}
 }
}
function wrap(node,cl){
 const box=el('div',cl)
 node.replaceWith(box);box.append(node)
 return box
}
function codeBlock(pre){
  const code=pre.querySelector('code')
  if(!code)return
  const text=code.textContent,lang=code.className.match(/\blanguage-([\w+-]+)/)?.[1]?.toLowerCase()||'text'
  if(hljs.getLanguage(lang)&&text.length<64000){
    try{code.innerHTML=hljs.highlight(text,{language:lang,ignoreIllegals:true}).value}catch{}
  }
  const box=wrap(pre,'codebox'),bar=el('div','bar')
  bar.append(el('span','',lang),action('复制代码',b=>{notify({action:'copyText',text});copied(b)}))
  box.prepend(bar)
}
function keepStableBlocks(content,frag){
  // The prefix of a growing response normally does not change. Leave it in the
  // document so its horizontal scroll positions and user selections survive.
  let same=0
  while(content.childNodes[same] && frag.childNodes[same] &&
        content.childNodes[same].isEqualNode(frag.childNodes[same]))same++
  while(content.childNodes.length>same)content.lastChild.remove()
  while(same-->0)frag.firstChild.remove()
  content.append(frag)
}
function render(content,source){
  try {
    const file=markdown.processSync(source)
    const tmp=document.createElement('template')
    tmp.innerHTML=String(file)
    const frag=tmp.content
    // Keep links inert until a real user click and disable all remote resources.
    for(const node of frag.querySelectorAll('img,video,iframe,object,audio,source,style,script,form')){
      node.replaceWith(document.createTextNode(node.getAttribute('alt')||''))
    }
    for(const a of frag.querySelectorAll('a')){
      const href=a.getAttribute('href')||''
      a.removeAttribute('href')
      if(!/^https?:\/\/[^\s]+$/i.test(href))continue
      a.href=href;a.title=href;a.rel='noreferrer noopener'
      a.addEventListener('click',e=>{
        e.preventDefault()
        if(e.isTrusted)notify({action:'url',url:href})
      })
    }
    for(const pre of frag.querySelectorAll('pre'))codeBlock(pre)
    for(const table of frag.querySelectorAll('table'))wrap(table,'tablebox')
    for(const display of frag.querySelectorAll('[data-math-display]')){
      const text=display.querySelector('annotation[encoding="application/x-tex"]')?.textContent
      const box=wrap(display,'equation')
      if(text)box.append(action('复制 TeX',b=>{notify({action:'copyText',text});copied(b)},'action texcopy'))
    }
    for(const math of frag.querySelectorAll('.katex:not(.katex-display > .katex)')){
      if(!math.closest('.katex-display'))math.classList.add('inline-formula')
    }
    addReferences(frag)
    keepStableBlocks(content,frag)
  } catch {
    content.replaceChildren(el('pre','source',source))
  }
}
function stripAnsi(text){
 return text.replace(/\x1B\][\s\S]*?(?:\x07|\x1B\\)/g,'').replace(/\x1b\[[0-?]*[ -/]*[@-~]/g,'').replace(/\r(?!\n)/g,'\n')
}
function fillTool(node,item){
 let details=node.querySelector('details')
 if(!details){
    details=el('details');details.append(el('summary'),el('pre','terminal'));node.append(details)
 }
 const summary=details.querySelector('summary')
 summary.textContent=(item.phase==='completed'?'✓  ':item.phase==='failed'?'!  ':'')+stripAnsi(item.title)
 summary.title=summary.textContent
 const pre=details.querySelector('pre'),text=stripAnsi(item.text||'等待输出…')
 pre.textContent=text
 if(item.title==='文件差异' && text.length<64000){
    try{pre.innerHTML=hljs.highlight(text,{language:'diff',ignoreIllegals:true}).value}
    catch{pre.textContent=text}
 }
}
function message(node,item){
 node.className='message '+item.kind
 if(item.kind==='tool'){fillTool(node,item);return}
 if(item.kind==='user'){
    const question=el('div','question')
    question.append(el('span','raw',item.text))
    node.replaceChildren(question);return
 }
 if(item.kind!=='answer'){
    node.replaceChildren(el('strong','',item.title),el('div','raw',item.text));return
 }
 const content=node.querySelector(':scope > .markdown')||el('div','markdown')
 if(node.dataset.source==='yes')content.replaceChildren(el('pre','source',item.text))
 else render(content,item.text)
 const tools=el('div','tools')
 tools.append(action('复制',b=>{notify({action:'copy',id:item.id});copied(b)}),
    action('存为笔记',()=>notify({action:'save',id:item.id})),
    action(node.dataset.source==='yes'?'排版':'原文',()=>{
       node.dataset.source=node.dataset.source==='yes'?'no':'yes'
       message(node,node._item)
    }))
 if(!content.isConnected)node.replaceChildren(content,tools)
 else node.querySelector(':scope > .tools')?.replaceWith(tools)
}
function apply(start,items,total,initial){
 const root=document.scrollingElement
 const nearEnd=root.scrollHeight-root.clientHeight-root.scrollTop<90
 const first=main.children.length===0 || initial
 const newQuestion=items.some((item,i)=>item.kind==='user'&&start+i>=main.children.length)
 for(let i=0;i<items.length;i++){
    const item=items[i],index=start+i
    let node=main.children[index]
    if(!node){node=el('article');main.append(node)}
    if(node._item?.id!==item.id){node.removeAttribute('data-source');node.replaceChildren()}
    node._item=item
    message(node,item)
 }
 while(main.children.length>total)main.lastElementChild.remove()
 if(first||nearEnd||newQuestion){
    const last=main.lastElementChild
    const follow=()=>{
      if(first&&last&&last.offsetHeight>root.clientHeight){
        root.scrollTop=Math.max(0,last.offsetTop-17)
      }else root.scrollTop=root.scrollHeight
    }
    follow()
    if(first)document.fonts.ready.then(follow)
 }
 return main.children.length
}
window.paperDesk={apply}
notify({action:'ready'})
