"use strict";
const $ = s => document.querySelector(s);
const esc = s => String(s ?? "").replace(/[&<>"']/g, c => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const paths = {
 back:'m15 4-8 8 8 8',search:'M20 20l-5-5 M17 10a7 7 0 1 1-14 0 7 7 0 1 1 14 0',more:'M4 12h.1 M12 12h.1 M20 12h.1',person:'M16 7a4 4 0 1 1-8 0 4 4 0 1 1 8 0 M4 21v-2a8 8 0 0 1 16 0v2Z',chat:'M3 4h18v13H10l-6 4v-4H3Z M7 9h10 M7 12h6',like:'M4 10h3v11H4z M10 10l4-7q3 0 2 6h4q2 0 1 4l-2 7H10z',mail:'M3 5h18v14H3z M3 6l9 7 9-7',music:'M9 18V5l11-2v12 M9 18c0 4-7 5-7 1s7-5 7-1 M20 15c0 4-7 5-7 1s7-5 7-1',check:'m4 12 5 5L20 6',compose:'M13 5H4v16h16v-9 M10 14l1-4 8-8 3 3-8 8z',share:'M5 11v10h14V11 M12 15V2 M7 7l5-5 5 5',load:'M20 12a8 8 0 1 1-8-8',filter:'M3 6h18 M6 12h12 M9 18h6',close:'m5 5 14 14 M19 5 5 19'
};
function icon(key){return '<svg aria-hidden="true" viewBox="0 0 24 24" class="ic" fill="'+(['like','person','more'].includes(key)?'currentColor':'none')+'" stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" stroke-width="'+(key==='more'?4:1.8)+'"><path d="'+paths[key]+'"/></svg>'}
function button(act,body,cls='',id='',label=''){return '<button class="'+cls+'" data-act="'+act+'" data-id="'+esc(id)+'"'+(label?' aria-label="'+esc(label)+'"':'')+'>'+body+'</button>'}
const tool=(act,key,label)=>button(act,icon(key),'icon','',label);
const art='../social/fairy-stage.jpg';
const names=['薛定谔那只猫','__TheEyes','zk3nrider','SunsetStation','-Windwalker','我的巧巧','w1llox_muzik','momoi_oishi','超光号 Lightfighter'];
const notices=[['新增粉丝','person','#fa4351','开始关注你了'],['评论和 @提及','chat','#3888ed','回复了你的评论'],['赞和通知','like','#ffad33','赞了你的评论']];
const music=[['歌曲','Fairy Stage','MeloX Sessions'],['专辑','圣日曜','w1llox_muzik'],['歌单','深夜放映室','SunsetStation']];
const categoryPeople=[[0,4],[2,3],[6,7,8]];
function noticeDescription(category,id){
 if(category===1&&id===3)return '在评论中 @了你';
 if(category===2&&id===8)return '你收藏的歌单更新了';
 return notices[category][3];
}
const avatar=(id)=>'<img class="avatar" alt="" src="assets/avatar-'+id+'.jpg">';
const cover=()=>'<img class="cover" alt="" src="'+art+'">';
const initial=()=>({
 order:[5,6,7,8,3,0,1],unread:{5:0,6:5,7:8,8:4,3:0,0:0,1:0},counts:[1,2,3],messages:{},drafts:{},followed:{},pinned:{5:true},replies:{},times:{5:'21:48',6:'20:16',7:'昨天',8:'周三',3:'周一',0:'11月12日',1:'11月8日'}
});
let db,stack,theme='dark',fault='',onlyUnread=false,playing=false,track=0,shareSet,shareNote='',sheet='',toastTimer,activeFlow,epoch=0;
const entries=[['inbox','mail','我的消息'],['contacts','compose','发起私信'],['chat','chat','聊天与音乐卡片'],['share','share','分享给好友']];
const scenarios=[
 ['','正常使用','inbox'],['loading','收件箱 · 加载中','inbox'],['error','收件箱 · 加载失败','inbox'],['empty','收件箱 · 暂无私信','inbox'],['read','收件箱 · 全部已读','inbox'],['mark','全部已读 · 请求失败','inbox'],['visitor','账号 · 未登录','inbox'],
 ['loading','联系人 · 加载中','contacts'],['error','联系人 · 加载失败','contacts'],['empty','联系人 · 无关注','contacts'],['loading','聊天 · 加载中','chat'],['error','聊天 · 历史加载失败','chat'],['new','聊天 · 首次对话','chat'],['send','聊天 · 下次发送失败','chat'],
 ['loading','分享 · 加载联系人','share'],['empty','分享 · 无联系人','share'],['error','分享 · 获取联系人失败','share'],['shareFail','分享 · 下次发送失败','share'],['empty','通知 · 暂无动态','notice']
];
function resetData(){
 ++epoch; db=initial();
 db.order.forEach((id,i)=>{const last=[{text:'我们一起听了 478 小时 5 分钟'},{res:1,text:'我的最新专辑，想给你听听。'},{res:0,text:'副歌这一段好喜欢。'},{res:2,text:'整理了一些适合深夜的歌。'},{text:'下周见！'},{text:'收到啦，谢谢推荐。'},{text:'刚刚听完，很好听。'}][i];
 db.messages[id]=[{text:'最近在听什么？'}, {mine:true,text:'在整理最近喜欢的音乐。'},last]});
 shareSet=new Set();shareNote='';onlyUnread=false;fault='';playing=false;track=0;
}
const page=()=>stack.at(-1);
function openPage(type,id=0){page().scroll=$('#content').scrollTop;stack.push({type,id,q:''});sheet='';render();$('#content').scrollTop=type==='chat'?$('#content').scrollHeight:0;updateNavigation()}
function goBack(){if(sheet){sheet='';render();return}if(stack.length>1){stack.pop();render();$('#content').scrollTop=page().scroll||0;updateNavigation()}else openPage('account')}
function start(type,mode=''){
 activeFlow=type; sheet='';fault=mode;shareSet.clear();shareNote='';onlyUnread=mode==='read';stack=[{type:'inbox',q:''}];
 if(type!=='inbox')stack.push({type,id:type==='chat'?(mode==='new'?4:6):0,q:''});
 if(type==='chat'&&!['loading','error'].includes(mode))db.unread[page().id]=0;
 if(mode==='read'){db.unread={};db.counts=[0,0,0]}
 render();$('#content').scrollTop=type==='chat'?$('#content').scrollHeight:0;updateNavigation();
}
function openChat(id){if(fault!=='error'&&fault!=='loading')db.unread[id]=0;openPage('chat',id)}
function notify(msg){clearTimeout(toastTimer);$('#toast').textContent=msg;toastTimer=setTimeout(()=>$('#toast').textContent='',2200)}
const badge=n=>n?'<span class="badge">'+n+'</span>':'';
function row({act,id,image,title,summary='',right='',end='',count=0}){
 return button(act,image+'<div class="fill"><div class="meta"><b>'+esc(title)+'</b>'+right+'</div><div class="subline"><span class="snippet">'+esc(summary)+'</span>'+badge(count)+'</div></div>'+end,'row',id);
}
function empty(title,action='',text='',symbol='mail'){return '<div class="empty">'+icon(symbol)+'<h3>'+esc(title)+'</h3>'+(action?button(action,text,'pill'):'')+'</div>'}
function listRows(ids){return [...ids].sort((a,b)=>Number(!!db.pinned[b])-Number(!!db.pinned[a])).map(id=>{const msg=db.messages[id]?.at(-1)||{};const summary=(msg.mine?'我：':'')+(msg.res!=null?'分享'+music[msg.res][0]+'《'+music[msg.res][1]+'》 · ':'')+(msg.text||'');return '<div class="conversation '+(db.pinned[id]?'pinned':'')+'">'+row({act:'chat',id,image:avatar(id),title:names[id],summary,count:db.unread[id],right:'<time>'+(db.pinned[id]?'置顶 · ':'')+esc(db.times[id])+'</time>'})+button('conversationMenu',icon('more'),'row-menu',id,'管理与'+names[id]+'的会话')+'</div>'}).join('')}
function inbox(){
 const rail='<div class="rail">'+[0,1,2,3,4,5,6].map(id=>button('chat',avatar(id)+'<small>'+names[id]+'</small>','',id)).join('')+'</div>';
 const cats=notices.map(([title,key,color,verb],id)=>row({act:'notice',id,image:'<span class="category" style="background:'+color+'">'+icon(key)+'</span>',title,summary:names[categoryPeople[id][0]]+' '+verb,end:badge(db.counts[id])||'<span class="arrow">›</span>'})).join('');
 return rail+cats+'<div class="split"><b>私信</b>'+button('filter',(onlyUnread?'仅看未读':'全部会话')+' ﹀')+'</div>'+(!db.order.length?empty('还没有私信','contacts','发起私信'):listRows(db.order.filter(i=>!onlyUnread||db.unread[i]))||empty('私信已全部读完','filter','查看全部会话'));
}
function searchField(label){return '<div class="search">'+icon('search')+'<input id="query" type="search" autocomplete="off" aria-label="'+label+'" placeholder="'+label+'" value="'+esc(page().q)+'"></div>'}
function matches(id){return names[id].toLowerCase().includes((page().q||'').trim().toLowerCase())}
function results(){
 const p=page();
 if(p.type==='search')return listRows(db.order.filter(matches))||empty('没有找到相关会话','clear','清除搜索','search');
 const ids=names.map((_,i)=>i).filter(matches);
 if(fault==='empty')return empty('暂无可联系的关注用户');
 return ids.map(id=>row({act:p.type==='share'?'select':'chat',id,image:avatar(id),title:names[id],summary:['音乐里的夜行者','在歌单里记录生活','戴上耳机，出门散步'][id%3],end:p.type==='share'?'<span class="check" aria-label="'+(shareSet.has(id)?'已选择':'未选择')+'">'+(shareSet.has(id)?'✓':'○')+'</span>':'<span class="arrow">›</span>'})).join('')||empty('没有找到联系人','clear','清除搜索','search');
}
function card(id){return button('resource',cover()+'<span><b>'+music[id][1]+'</b><small>'+music[id][0]+' · '+music[id][2]+'</small></span>','card',id)}
function thread(id){
 let msgs=db.messages[id]||[];
 return msgs.length?'<div class="thread"><div class="date">'+esc(db.times[id]||'今天')+'</div>'+msgs.map((m,i)=>'<div class="message '+(m.mine?'mine':'')+'">'+(m.mine?'':button('profile',avatar(id),'',id,names[id]+'的主页'))+'<div class="bubble">'+esc(m.text)+(m.res==null?'':card(m.res))+(m.status==='failed'?button('resend','发送失败 · 点此重试','retry',i):m.status==='pending'?'<small class="pending">　发送中…</small>':'')+'</div></div>').join('')+'</div>':empty('发条消息，聊聊音乐吧','','','chat');
}
function screen(p){
 switch(p.type){
 case 'inbox': return inbox();
 case 'contacts':case 'share':case 'search': return (p.type==='share'?card(p.id)+'<input class="note" id="note" placeholder="附上一句话…" aria-label="分享留言" value="'+esc(shareNote)+'">':'')+searchField(p.type==='search'?'搜索会话昵称':'搜索关注的人')+'<div id="results">'+results()+'</div>';
 case 'chat':return thread(p.id);
 case 'notice':return fault==='empty'?empty('暂时没有新动态'):categoryPeople[p.id].map(id=>row({act:p.id===0?'profile':'activity',id,image:avatar(id),title:p.id===2&&id===8?'歌单更新':names[id],summary:noticeDescription(p.id,id),right:'<time>今天</time>',end:'<span class="arrow">›</span>'})).join('');
 case 'activity':{const comment=stack.at(-2).id===1;
 if(!comment&&p.id===8)return '<div class="thread"><div class="date">今天 · 系统通知</div><h3>你收藏的歌单有更新</h3><p>深夜放映室添加了新歌。</p>'+card(2)+'</div>';
 return '<div class="thread"><div class="date">今天 · 我的评论</div>'+row({act:'profile',id:p.id,image:avatar(p.id),title:names[p.id],summary:comment?(p.id===3?'@你 一起来听这段现场。':'回复你：这首歌的现场也很好听。'):'赞了你的评论'})+'<blockquote>“前奏一响，就想起了去看现场的那天。”</blockquote>'+card(0)+((comment&&db.replies[p.id])||[]).map(t=>'<p>我：'+esc(t)+'</p>').join('')+'</div>'}
 case 'profile':return '<div class="hero">'+avatar(p.id)+'<h2>'+names[p.id]+'</h2><p>在歌单里记录生活</p>'+button('follow',db.followed[p.id]?'已关注':'关注','pill',p.id)+button('chat','发私信','primary',p.id)+'</div>';
 case 'resource':{const id=p.id;return '<div class="hero">'+cover()+'<p>'+music[id][0]+'</p><h2>'+music[id][1]+'</h2><p>'+music[id][2]+'</p>'+button('playResource',playing&&track===id?'暂停':'播放','primary',id)+button('share','分享给好友','pill',id)+'</div>'}
 case 'account':return row({act:'inbox',image:icon('mail'),title:'我的消息',summary:'私信与互动通知',end:badge(Object.values(db.unread).reduce((a,b)=>a+b,0)+db.counts.reduce((a,b)=>a+b,0))});
 }
}
function isBlocked(){return ['error','loading','visitor'].includes(fault)}
function updateNavigation(){
 const device=$('.device'), offset=$('#content').scrollTop;
 device.style.setProperty('--material-opacity',String(Math.min(1,Math.max(0,offset/32))));
 device.classList.toggle('compact-title',offset>=46);
}
function render(){
 const p=page(), type=p.type, device=$('.device');
 device.dataset.theme=theme;
 const largeTitle=type==='inbox'&&!isBlocked();
 device.classList.toggle('large-navigation',largeTitle);
 $('#entry').innerHTML=entries.map(([key,ic,label])=>button('entry',icon(ic)+label,activeFlow===key?'on':'',key)).join('');
 document.querySelectorAll('[data-act="theme"]').forEach(el=>{el.classList.toggle('on',el.dataset.id===theme);el.setAttribute('aria-pressed',el.dataset.id===theme)});
 const title={inbox:'我的消息',contacts:'发起私信',chat:names[p.id],share:'分享给好友',notice:notices[p.id]?.[0],profile:'个人主页',search:'搜索私信',resource:'音乐详情',activity:'互动详情',account:'我的'}[type];
 const actions=type==='inbox'?tool('search','search','搜索私信')+tool('menu','more','消息操作'):type==='chat'?button('profile',icon('person'),'icon',p.id,'查看个人主页'):'';
 $('header').innerHTML=tool('back','back','返回')+'<strong'+(largeTitle?' aria-hidden="true"':'')+'>'+esc(title)+'</strong><div class="tools">'+(isBlocked()?'':actions)+'</div>';
 $('#content').innerHTML=fault==='error'?empty('加载失败','retry','重新加载'):fault==='visitor'?empty('登录后查看消息','retry','体验模拟登录','person'):fault==='loading'?empty('正在加载…','retry','完成模拟加载','load'):(largeTitle?'<h2 class="inbox-title">'+esc(title)+'</h2>':'')+screen(p);
 let foot='';
 if(!isBlocked()){
 if(type==='chat'||(type==='activity'&&stack.at(-2)?.id===1)){
 const draft=type==='chat'?db.drafts[p.id]||'':p.draft||'';
 foot='<form class="composer"><input id="draft" aria-label="消息内容" placeholder="'+(type==='chat'?'发消息…':'回复评论…')+'" value="'+esc(draft)+'"><button class="primary" id="send" '+(draft.trim()?'':'disabled')+'>发送</button></form>';
 }else if(type==='share')foot='<div class="actionbar"><button class="primary" data-act="sendShare" '+(shareSet.size?'':'disabled')+'>发送'+(shareSet.size?' ('+shareSet.size+')':'')+'</button></div>';
 }
 $('footer').innerHTML=foot;updateNavigation();renderSheet();
}
let managedID=0;
function renderSheet(){
 const menus={
 conversationMenu:[names[managedID],button('pin',db.pinned[managedID]?'取消置顶':'置顶会话')+button('readOne',db.unread[managedID]?'标为已读':'标为未读')],
 menu:['消息操作',button('contacts',icon('compose')+'发起私信')+button('filter',icon('filter')+(onlyUnread?'查看全部会话':'只看未读私信'))+button('confirmRead',icon('check')+'将全部消息标为已读')+button('refresh',icon('load')+'刷新消息')],
 confirmRead:['将所有私信和通知标为已读？',button('markRead','全部标为已读')],
 shareFail:['分享失败，请重试',button('sendShare','重新发送')],
 markFail:['标记失败，请重试',button('markRead','重新标为已读')]
 };
 const menu=menus[sheet];
 $('#overlay').innerHTML=menu?'<div class="scrim"><div role="dialog" aria-modal="true" aria-label="'+menu[0]+'" class="sheet"><h3>'+menu[0]+'</h3>'+menu[1]+button('dismiss','取消')+'</div></div>':'';
 if(menu)$('#overlay button')?.focus();
 $('#content').inert=$('header').inert=$('footer').inert=!!menu;
}
function append(id,msg){
 (db.messages[id]??=[]).push(msg);
 db.order=[id,...db.order.filter(x=>x!==id)];db.times[id]='刚刚';
}
function deliver(id,msg){
 msg.status='pending';const generation=epoch,fail=fault==='send';
 if(fail)fault='';
 render();$('#content').scrollTop=$('#content').scrollHeight;
 setTimeout(()=>{if(generation!==epoch)return;msg.status=fail?'failed':'';if(page().type==='chat'&&page().id===id){
 // Update the conversation without interrupting a new draft in the composer.
 $('#content').innerHTML=thread(id);$('#content').scrollTop=$('#content').scrollHeight;
 }},420);
}
document.addEventListener('input',e=>{
 const el=e.target,p=page();
 if(el.id==='query'){p.q=el.value;$('#results').innerHTML=results()}
 if(el.id==='note')shareNote=el.value;
 if(el.id==='draft'){if(p.type==='chat')db.drafts[p.id]=el.value;else p.draft=el.value;$('#send').disabled=!el.value.trim()}
});
document.addEventListener('submit',e=>{
 e.preventDefault();const p=page(),text=$('#draft')?.value.trim();
 if(!text)return;
 if(p.type==='activity'){(db.replies[p.id]??=[]).push(text);p.draft='';render();notify('已回复');return}
 const msg={mine:true,text};db.drafts[p.id]='';append(p.id,msg);deliver(p.id,msg);
});
function normalScenario(){fault='';$('#scenario').value='0'}
function handle(act,arg){
 const id=Number(arg),p=page();
 switch(act){
 case 'entry':normalScenario();start(arg);$('#lab').classList.remove('visible');break;
 case 'lab':$('#lab').classList.toggle('visible');break;
 case 'theme':theme=arg;render();break;
 case 'reset':normalScenario();resetData();start('inbox');notify('已恢复演示数据');break;
 case 'back':if(isBlocked()||fault==='empty')normalScenario();goBack();break;
 case 'retry':normalScenario();if(p.type==='chat')db.unread[p.id]=0;render();break;
 case 'clear':p.q='';render();$('#query')?.focus();break;
 case 'search':openPage('search');$('#query').focus();break;
 case 'chat':if(fault==='empty')normalScenario();openChat(id);break;
 case 'profile':case 'resource':case 'activity':openPage(act,id);break;
 case 'notice':db.counts[id]=0;openPage(act,id);break;
 case 'inbox':start('inbox');break;
 case 'contacts':normalScenario();openPage('contacts');break;
 case 'follow':db.followed[id]=!db.followed[id];render();break;
 case 'refresh':sheet='';render();notify('已刷新');break;
 case 'conversationMenu':managedID=id;sheet=act;renderSheet();break;
 case 'pin':db.pinned[managedID]=!db.pinned[managedID];sheet='';render();break;
 case 'readOne':db.unread[managedID]=db.unread[managedID]?0:1;sheet='';render();break;
 case 'select':if(shareSet.has(id))shareSet.delete(id);else shareSet.add(id);render();break;
 case 'filter':onlyUnread=!onlyUnread;sheet='';render();break;
 case 'markRead':if(fault==='mark'){normalScenario();sheet='markFail'}else{db.counts=[0,0,0];db.unread={};sheet='';notify('所有消息已标为已读')}render();break;
 case 'share':shareSet.clear();shareNote='';openPage('share',id);break;
 case 'sendShare':
 if(!shareSet.size)return;
 if(fault==='shareFail'){normalScenario();sheet='shareFail';render();break}
 for(const recipient of shareSet)append(recipient,{mine:true,res:p.id,text:shareNote.trim()});
 shareSet.clear();shareNote='';sheet='';goBack();notify('已分享给好友');break;
 case 'resend':{const msg=db.messages[p.id]?.[id];if(msg?.status==='failed')deliver(p.id,msg);break}
 case 'playResource':playing=track===id?!playing:true;track=id;render();break;
 case 'dismiss':sheet='';render();break;
 case 'menu':case 'confirmRead':sheet=act;renderSheet();break;
 }
}
document.addEventListener('click',e=>{
 if(e.target.classList.contains('scrim')){handle('dismiss');return}
 const el=e.target.closest('[data-act]');if(el)handle(el.dataset.act,el.dataset.id);
});
document.addEventListener('keydown',e=>{
 if(e.key==='Escape'){
 if($('#lab').classList.contains('visible'))$('#lab').classList.remove('visible');
 else if(sheet||stack.length>1)handle('back');
 }
});
$('#scenario').innerHTML=scenarios.map((s,i)=>'<option value="'+i+'">'+s[1]+'</option>').join('');
$('#scenario').onchange=e=>{
 const [mode,,type]=scenarios[Number(e.target.value)];resetData();
 if(mode==='empty'&&type==='inbox'){db.order=[];db.messages={};db.unread={}}
 start(type,mode);$('#lab').classList.remove('visible');
};
resetData();start('inbox');
// A row's keyboard action and context menu expose the same controls as a swipe.
const content=$('#content');
content.addEventListener('scroll',updateNavigation,{passive:true});
let gesture=null;
content.addEventListener('touchstart',event=>{
 const t=event.touches[0],row=event.target.closest('.conversation');
 gesture={x:t.clientX,y:t.clientY,top:content.scrollTop===0,id:row?.querySelector('[data-act=chat]').dataset.id};
},{passive:true});
content.addEventListener('touchend',event=>{
 if(!gesture)return;
 const t=event.changedTouches[0],dx=t.clientX-gesture.x,dy=t.clientY-gesture.y;
 if(gesture.id!=null&&dx < -48&&Math.abs(dy)<28)handle('conversationMenu',gesture.id);
 else if(gesture.top&&dy>80&&Math.abs(dx)<35&&['inbox','chat'].includes(page().type)&&!isBlocked())handle('refresh');
 gesture=null;
},{passive:true});
content.addEventListener('contextmenu',event=>{
 const row=event.target.closest('.conversation');if(!row)return;
 event.preventDefault();handle('conversationMenu',row.querySelector('[data-act=chat]').dataset.id);
});
