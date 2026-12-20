const $ = id => document.getElementById(id)
const root = document.documentElement
let zh = (localStorage.lang || navigator.language).startsWith('zh')
let theme = localStorage.theme || (matchMedia('(prefers-color-scheme: light)').matches ? 'light' : 'dark')
let mode = 'panel', last = 'strip', chart = 'panel'
const t = (cn, en) => zh ? cn : en
const controls = [...document.querySelectorAll('[data-i18n],[data-zh]')]
controls.forEach(el => el.dataset.en = el.textContent)
const hud = $('hud'), screenBox = $('screen')
for(let i=0;i<52;i++){
  const path = document.createElementNS('http://www.w3.org/2000/svg','path')
  path.setAttribute('d', 'M -20 '+(240+i*6)+' C 170 '+(570+i*4)+' 340 '+(50+i*10)+' 640 '+(160+i*2))
  path.setAttribute('opacity', .34+i/110)
  $('lines').append(path)
}
const asset = name => (zh?'zh/':'en/')+name+'-'+theme+'.png'
const hits = [32,63,45,76,55,77,81,90,65,73,88,98,94,89,68,90,96,85,78,75,90,98,82,92]
function bars(){
  $('bars').replaceChildren()
  const days = chart === 'days'
  const values = days ? [210000,620000,920000,415000,806000,288000,514000] :
    hits.map((hit,i)=>350+(31000+1500*i)*(chart==='total'?1:1-hit/100))
  values.forEach((v,i)=>{
    const b = document.createElement('button')
    const text = (days?t('第 '+(i+1)+' 天','Day '+(i+1)):t('请求 ','Request ')+(i+1))+' · '+Math.round(v).toLocaleString()+' tokens'
    b.setAttribute('aria-label',text)
    b.onpointerenter=b.onfocus=()=> $('tip').textContent=text
    b.onpointerleave=b.onblur=()=> $('tip').textContent=''
    $('bars').append(b)
  })
}
function menu(on){
  $('popover').hidden=!on
  $('menu').setAttribute('aria-pressed',on)
}
function render(){
  root.lang=zh?'zh-CN':'en'
  root.dataset.theme=theme
  controls.forEach(el=>el.textContent=zh?el.dataset.zh:el.dataset.en)
  $('lang').textContent=t('EN','中文')
  $('theme').textContent=theme==='dark'?'☼':'☾'
  $('theme').ariaLabel=t('切换外观','Switch appearance')
  $('menu').ariaLabel=t('菜单栏面板','Menu bar panel')
  const panel=mode==='panel', short=mode.startsWith('short')
  hud.className=short?'short':mode
  $('product').src=asset(panel?chart:mode)
  $('strip').src=asset('strip')
  $('quotas').src=asset('short-quotas')
  $('popover').src=asset('menu')
  $('chart').hidden=$('bars').hidden=!panel
  $('grip').ariaLabel=short?t('恢复完整浮条','Full strip'):t('缩短','Shorten')
  $('expand').ariaLabel=panel?t('收起','Collapse'):t('展开','Expand')
  $('hint').textContent=panel?t('试试切换图表，或点右上角的心电图打开菜单栏面板。','Switch charts or click the waveform above for the menu bar panel.'):t('点四个小点切换长短，点击数值展开，拖动试试。','Click the dots to resize, a metric to expand, or drag to move.')
  $('tip').textContent=''
  document.querySelectorAll('[data-mode]').forEach(b=>b.setAttribute('aria-pressed',b.dataset.mode===mode))
  document.querySelectorAll('[data-chart]').forEach((b,i)=>{
    b.ariaLabel=t(['新增','总量','7 天'][i],['Fresh','Total','7 days'][i])
    b.setAttribute('aria-pressed',b.dataset.chart===chart)
  })
  bars()
}
function choose(next){
  mode=next
  if(mode!=='panel') last=mode
  hud.style.transform=''
  render()
}
$('lang').onclick=()=>{zh=!zh;localStorage.lang=zh?'zh':'en';render()}
$('theme').onclick=()=>{theme=theme==='dark'?'light':'dark';localStorage.theme=theme;render()}
$('menu').onclick=()=>menu($('popover').hidden)
$('popover').onclick=()=>menu(false)
document.onkeydown=e=>{if(e.key==='Escape')menu(false)}
document.addEventListener('pointerdown',e=>{if(!e.target.closest('#menu,#hud,#popover'))menu(false)})
document.querySelectorAll('[data-mode]').forEach(b=>b.onclick=()=>choose(b.dataset.mode))
document.querySelectorAll('[data-chart]').forEach(b=>b.onclick=()=>{chart=b.dataset.chart;render()})
$('expand').onclick=()=>choose(mode==='panel'?last:'panel')
$('grip').onclick=()=>choose(mode.startsWith('short')?'strip':last==='short-quotas'?last:'short-session')
let drag
hud.onpointerdown=e=>{
  if(e.button!==0)return
  const r=hud.getBoundingClientRect()
  drag={x:e.clientX,y:e.clientY,r}
}
hud.onpointermove=e=>{
  if(!drag || !e.buttons)return
  const dx=e.clientX-drag.x,dy=e.clientY-drag.y
  if(Math.hypot(dx,dy)<4&&!drag.moved)return
  drag.moved=true
  hud.setPointerCapture(e.pointerId)
  const box=screenBox.getBoundingClientRect()
  const clamp=(v,limit)=>Math.min(limit,Math.max(-limit,v))
  const x=clamp(drag.r.left-box.left+dx-(box.width-drag.r.width)/2,(box.width-drag.r.width)/2)
  const y=clamp(drag.r.top-box.top+dy-(box.height-drag.r.height)/2-18,(box.height-drag.r.height-38)/2)
  hud.style.transform='translate('+x+'px,'+y+'px)'
}
hud.addEventListener('click',e=>{if(drag?.moved&&e.detail)e.stopImmediatePropagation();drag=null},true)
hud.onpointercancel=()=>drag=null
hud.ondblclick=()=>hud.style.transform=''
window.onresize=()=>hud.style.transform=''
$('copy').onclick=async()=>{
  const code=document.querySelector('code')
  try{await navigator.clipboard.writeText(code.textContent);$('copy').textContent=t('已复制','Copied')}
  catch{getSelection().selectAllChildren(code);$('copy').textContent=t('已选中，请手动复制','Selected · copy manually')}
  setTimeout(()=>$('copy').textContent=t('复制','Copy'),2200)
}
render()
