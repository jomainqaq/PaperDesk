import fs from 'node:fs'
import path from 'node:path'
import {brotliDecompressSync} from 'node:zlib'

// WOFF2 directory, OpenType 'name' (known tag index 5). Only the pinned KaTeX fonts.
function names(file) {
  const b=fs.readFileSync(file)
  if(b.toString('ascii',0,4)!=='wOF2'||b.toString('ascii',4,8)==='ttcf') throw Error('Unexpected font: '+file)
  let p=48, offset=0, nameStart, nameSize
  function uintBase128(){
    let n=0
    for(let i=0;i<5;i++){
      const byte=b.readUInt8(p++)
      n=n*128+(byte&127)
      if(byte<128)return n
    }
    throw Error('Invalid WOFF2 size')
  }
  for(let i=0;i<b.readUInt16BE(12);i++){
    const flags=b.readUInt8(p++), tag=flags&63, transform=flags>>6
    if(tag===63)p+=4
    const raw=uintBase128(), transformed=(tag===10||tag===11)?transform===0:transform!==0
    const size=transformed?uintBase128():raw
    if(tag===5){nameStart=offset; nameSize=size}
    offset+=size
  }
  if(!nameSize)throw Error('Font name table missing: '+file)
  const t=brotliDecompressSync(b.subarray(p,p+b.readUInt32BE(20)),{maxOutputLength:16*1024*1024}).subarray(nameStart,nameStart+nameSize)
  const info={}
  for(let i=0;i<t.readUInt16BE(2);i++){
    const a=6+i*12, platform=t.readUInt16BE(a), key=t.readUInt16BE(a+6)
    if(![0,13,14].includes(key)||![0,1,3].includes(platform))continue
    const start=t.readUInt16BE(4)+t.readUInt16BE(a+10)
    const d=Buffer.from(t.subarray(start,start+t.readUInt16BE(a+8)))
    const str=platform===1?d.toString('latin1'):d.swap16().toString('utf16le')
    if(!info[key]||platform===3)info[key]=str.replace(/\r\n?/g,'\n').trim()
  }
  return info
}
export function inspectFonts(dir){
  return fs.readdirSync(dir).filter(n=>n.endsWith('.woff2')).sort().map(n=>({file:n,...names(path.join(dir,n))}))
}

export function fontNotices(dir) {
  const groups=new Map()
  const fonts=inspectFonts(dir)
  if (!fonts.length) throw Error('No bundled fonts')
  for (const font of fonts) {
    const notice=font[13]
    const family=font.file.split('-')[0]
    if (!notice?.includes('SIL Open Font License, Version 1.1') ||
        !notice.includes('Reserved Font Name '+family+'.') ||
        !notice.includes('Khan Academy') || !notice.includes('Design Science, Inc.')) {
      throw Error('Review the font licensing metadata before bundling '+font.file)
    }
    if(!groups.has(notice))groups.set(notice,[])
    groups.get(notice).push(font.file)
  }
  const terms=fs.readFileSync(new URL('OFL-1.1.txt',import.meta.url),'utf8')
  if (!terms.startsWith('SIL OPEN FONT LICENSE Version 1.1') || !terms.trim().endsWith('OTHER DEALINGS IN THE FONT SOFTWARE.'))throw Error('Incomplete OFL')
  return 'KaTeX font files (SIL OFL-1.1)\n\n'+[...groups].map(([notice,files])=>files.join(', ')+'\n'+notice).join('\n\n')+
         '\n\nOfficial text: https://openfontlicense.org/documents/OFL.txt\n\n'+terms
}

if(process.argv.includes('--verify')){
  const value=fontNotices('Renderer/fonts')
  if(fs.readFileSync('Renderer/fonts/OFL.txt','utf8')!==value ||
     !fs.readFileSync('Renderer/THIRD_PARTY_NOTICES.txt','utf8').includes(value)){
    throw Error('Font notices do not match the shipped fonts; rebuild Web assets.')
  }
  console.log('Verified bundled OFL license, copyrights and reserved names')
}
