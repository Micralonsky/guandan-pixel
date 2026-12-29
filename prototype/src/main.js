/* 掼蛋像素局 · 浏览器可玩原型（规则/AI/特效与 Godot 工程同构） */
const canvas = document.getElementById('game');
const ctx = canvas.getContext('2d');
ctx.imageSmoothingEnabled = false;

/* 文本输入用原生 <input> 覆盖层：拥有真实光标与中文输入法支持 */
const txt = document.createElement('input');
txt.type = 'text';
txt.maxLength = 16;
txt.style.cssText = 'position:fixed;display:none;z-index:20;background:transparent;border:none;outline:none;'
  + 'color:#F5EFD6;caret-color:#FFD166;font-family:"Microsoft YaHei",sans-serif;font-weight:bold;';
document.body.appendChild(txt);
let txtGuard = false;

const IMG = { cards:new Image(), avatars:new Image(), ui:new Image() };
IMG.cards.src = window.CARDS_B64;
IMG.avatars.src = window.AVATARS_B64;
IMG.ui.src = window.UI_B64;

const DEFAULT_SEATS = () => [
  { name:'你',   gender:'male',   is_ai:false, voice_id:'male_a',   avatar:0, style:'steady' },
  { name:'阿花', gender:'female', is_ai:true,  voice_id:'female_a', avatar:3, style:'aggressive' },
  { name:'老K',  gender:'male',   is_ai:true,  voice_id:'male_b',   avatar:1, style:'steady' },
  { name:'小柚', gender:'female', is_ai:true,  voice_id:'female_b', avatar:4, style:'bomber' },
];

const G = {
  scene:'lobby', mode:'solo', isHost:true,
  seats:DEFAULT_SEATS(),
  hands:[[],[],[],[]], selected:[], last:null, owner:-1, turn:0, passRun:0,
  level:2, roundNo:1, finishOrder:[], lastResult:null,
  resultStage:'', result:null,  // 结算弹窗：'' / 'summary' / 'levelup' / 'won'
  phase:'idle', tributeQueue:[], tribute:null, tributeMode:'', tributeStarter:-1, flipCard:-1,
  subtitle:'', subtitleTimer:0, status:'', banner:'',
  roomCode:'GUANDAN', addr:'127.0.0.1', relay:'127.0.0.1',
  localSeat:0, authority:true, aiTimer:0, sortMode:0,
  counts:[27,27,27,27], finished:[false,false,false,false], reported:[false,false,false,false],
  clientHand:[], clientLast:null, clientLevel:2, clientTurn:false,
  bc:null, seed:0, starField:[], editing:null, time:0,
  avatarImgs:{}, uploadSeat:-1
};
for (let i=0;i<36;i++) G.starField.push({x:Math.random()*960,y:Math.random()*540,s:Math.random()*0.6+0.2});
let hitboxes = [], hoverId = null;

/* ---------- 通用按钮绘制与命中 ---------- */
function drawBtn(x,y,w,h,label,accent=COL.gold,onClick=null,disabled=false) {
  const hovered = !disabled && hoverId && hoverId.x===x && hoverId.y===y;
  ctx.fillStyle = disabled ? '#262744' : (hovered ? shade(accent,-0.35) : '#353562');
  ctx.fillRect(x,y,w,h);
  ctx.fillStyle = disabled ? '#444566' : (hovered ? COL.gold : accent);
  ctx.fillRect(x,y,w,2); ctx.fillRect(x,y+h-2,w,2); ctx.fillRect(x,y,2,h); ctx.fillRect(x+w-2,y,2,h);
  ctx.fillStyle = COL.gold; ctx.fillRect(x+4,y+4,3,3); ctx.fillRect(x+w-7,y+4,3,3);
  text(ctx,label,x+w/2,y+h/2, h>=40?16:13, disabled?'#8888A8':(hovered?COL.gold:COL.cream),'center');
  if (onClick && !disabled) hitboxes.push({x,y,w,h,onClick});
}
function shade(hex, amt) {
  const n = parseInt(hex.slice(1),16);
  let r=(n>>16)&255, g=(n>>8)&255, b=n&255;
  r=clampi(r*(1+amt),0,255); g=clampi(g*(1+amt),0,255); b=clampi(b*(1+amt),0,255);
  return `rgb(${r},${g},${b})`;
}

/* ---------- 语音字幕 ---------- */
function speak(seatCfg, line, display) {
  const nm = seatCfg.name || '玩家';
  const txt = display ? `${nm}：${display}` : '';
  if (txt) { G.subtitle = txt; G.subtitleTimer = 2.4; }
  sfx.speak(seatCfg.voice_id || 'male_a', line, txt, seatCfg.gender, t => { G.subtitle=t; G.subtitleTimer=2.4; });
}
function voiceLine(interp) {
  if (interp.type===T.JOKER_BOMB) return 'joker';
  if (interp.type===T.FLUSH_STRAIGHT) return 'flush';
  if (interp.type===T.BOMB) return 'bomb';
  return 'play';
}

/* ---------- 联机（同浏览器多标签 BroadcastChannel 演示） ---------- */
function bcSend(msg) { if (G.bc) G.bc.postMessage(msg); }
function openRoom() {
  G.authority = true; G.localSeat = 0;
  if (G.bc) G.bc.close();
  G.bc = new BroadcastChannel('guandan_' + G.roomCode.toUpperCase());
  G.bc.onmessage = e => handleAuthorityMsg(e.data);
  G.status = `房间 ${G.roomCode.toUpperCase()} 已开启（同浏览器其他标签可加入）`;
}
function joinRoom() {
  G.authority = false;
  if (G.bc) G.bc.close();
  G.bc = new BroadcastChannel('guandan_' + G.roomCode.toUpperCase());
  G.bc.onmessage = e => handleClientMsg(e.data);
  bcSend({t:'hello', from:'client'});
  G.status = `正在加入房间 ${G.roomCode.toUpperCase()} ...`;
}
function handleAuthorityMsg(m) {
  if (m.from_authority) return;
  if (m.t==='hello') {
    const free = G.seats.findIndex((s,i)=> i>0 && !s.claimed);
    if (free<0) { bcSend({t:'error',msg:'房间已满'}); return; }
    G.seats[free].is_ai = false; G.seats[free].claimed = true;
    G.seats[free].name = '玩家'+(free+1);
    bcSend({t:'welcome', seat:free, seats:G.seats});
    bcSend({t:'room_update', seats:G.seats, from_authority:true});
    G.status = `玩家加入座位 ${free+1}`;
  } else if (m.t==='play') {
    applyPlay(m.seat, m.cards, true);
  } else if (m.t==='pass') {
    applyPass(m.seat, true);
  }
}
function handleClientMsg(m) {
  switch (m.t) {
    case 'welcome':
      G.localSeat = m.seat; G.seats = JSON.parse(JSON.stringify(m.seats)); syncCustomAvatars(); G.status = `加入成功，座位 ${m.seat+1}`; break;
    case 'room_update': G.seats = JSON.parse(JSON.stringify(m.seats)); syncCustomAvatars(); break;
    case 'round': G.roundNo=m.round_no; G.level=m.level; G.resultStage=''; G.result=null; fx.popups=[]; break;
    case 'deal':
      if (m.to_seat !== G.localSeat) return;
      G.clientHand = m.hand.slice(); G.counts = m.counts.slice(); G.hand = G.clientHand;
      G.finished = [false,false,false,false]; sfx.play('deal'); break;
    case 'turn':
      G.counts = m.counts.slice(); G.finished = (m.finish_order||[]).map(s=>false);
      (m.finish_order||[]).forEach(s=>G.finished[s]=true);
      G.clientLevel = m.level; G.clientLast = m.last_play; G.clientTurn = (m.seat===G.localSeat);
      G.turn = m.seat; G.banner = m.last_play ? describe(m.last_play.interp) : '自由出牌';
      break;
    case 'play':
      visualPlay(m.seat,m.cards,m.interp); G.counts=m.counts.slice();
      G.finished=[false,false,false,false]; (m.finish_order||[]).forEach(s=>G.finished[s]=true);
      if (m.seat===G.localSeat) { G.clientHand = removeCards(G.clientHand,m.cards); }
      speak(G.seats[m.seat], voiceLine(m.interp), ''); break;
    case 'pass': G.banner = `${G.seats[m.seat].name} 不出`; sfx.play('pass'); break;
    case 'reported':
      G.reported[m.seat] = true;
      G.subtitle = `${G.seats[m.seat].name} 报牌：还剩 ${m.remaining} 张`; G.subtitleTimer=2.6;
      sfx.speak(G.seats[m.seat].voice_id,'report',G.subtitle,G.seats[m.seat].gender,t=>{G.subtitle=t;G.subtitleTimer=2.6;});
      break;
    case 'borrow':
      G.subtitle = `${G.seats[m.seat].name} 借风出牌`; G.subtitleTimer=2.6;
      sfx.speak(G.seats[m.seat].voice_id,'borrow',G.subtitle,G.seats[m.seat].gender,t=>{G.subtitle=t;G.subtitleTimer=2.6;});
      break;
    case 'result':
      G.result = m.result; G.phase='round_end';
      G.resultStage = m.result.passed_a ? 'won' : 'summary';
      G.finishOrder = (m.result.finish_order||[]).slice();
      G.counts = (m.result.remaining||[]).map(h=>h.length);
      G.finished = [0,1,2,3].map(i=>G.finishOrder.includes(i));
      fx.effect(m.result.passed_a?'win':'levelup', 480, 220);
      break;
    case 'back': G.resultStage=''; G.result=null; G.phase='idle'; G.scene='lobby'; break;
    case 'error': G.status = m.msg; break;
  }
}

/* ---------- 对局逻辑 ---------- */
function syncCustomAvatars() {
  G.seats.forEach((s, i) => {
    if (s.customAvatar) {
      if (!G.avatarImgs[i] || G.avatarImgs[i].src !== s.customAvatar) {
        const im = new Image(); im.src = s.customAvatar; G.avatarImgs[i] = im;
      }
    } else {
      delete G.avatarImgs[i];
    }
  });
}
function startMatch(cfg) {
  G.seats = cfg.seats.map(s => ({...s}));
  syncCustomAvatars();
  G.level = 2; G.roundNo = 1; G.lastResult = null;
  G.resultStage = ''; G.result = null;
  G.scene = 'table';
  startRound();
}
function startRound() {
  const dealInfo = dealHands(G.roundNo * 7919 + G.level * 131 + Math.floor(Math.random()*9999));
  G.hands = dealInfo.hands;
  G.flipCard = dealInfo.flip_card;
  G.selected = []; G.last = null; G.owner = -1; G.passRun = 0;
  G.finishOrder = []; G.phase = 'playing'; G.resultStage = '';
  G.tributeQueue = []; G.tribute = null; G.tributeMode = '';
  G.tributeStarter = -1;
  G.reported = [false,false,false,false];
  G.banner = '自由出牌'; fx.popups = []; G.played=[null,null,null,null];
  // 逆时针出牌：(seat + 1) % 4 为下家；首局翻牌定首出者，之后默认上局头游方先出
  const starter = G.lastResult ? G.lastResult.finish_order[0] : dealInfo.starter;
  G.turn = starter;
  sfx.play('deal');
  if (G.authority) {
    bcSend({t:'round', round_no:G.roundNo, level:G.level, from_authority:true});
    for (let s=1;s<4;s++) if (!G.seats[s].is_ai)
      bcSend({t:'deal', hand:G.hands[s], counts:G.hands.map(h=>h.length), to_seat:s, from_authority:true});
    if (G.roundNo>1 && G.lastResult) setupTribute();
  }
  syncCounts();
  if (G.authority) broadcastTurn();
  if (!G.lastResult) {
    const flipName = describe({type:T.SINGLE, main_rank:rankOf(G.flipCard), main_power:powerOf(rankOf(G.flipCard),G.level), length:1});
    G.subtitle = `翻牌 ${flipName}：${G.seats[starter].name} 先出`; G.subtitleTimer = 2.8;
  }
  speak(G.seats[G.localSeat], 'deal', '开始发牌，请各位坐好咯');
}
function syncCounts() {
  G.counts = G.hands.map(h=>h.length);
  G.finished = [0,1,2,3].map(i=>G.finishOrder.includes(i));
}
function broadcastTurn() {
  bcSend({t:'turn', seat:G.turn, level:G.level, last_play:G.last,
    counts:G.counts, finish_order:G.finishOrder, from_authority:true});
}
function myHand() { return G.authority ? G.hands[G.localSeat] : G.clientHand; }
function currentLast() { return G.authority ? G.last : G.clientLast; }
function currentLevel() { return G.authority ? G.level : G.clientLevel; }
function canAct() { return G.phase==='playing' && !G.resultStage && (G.authority ? (G.turn===G.localSeat) : G.clientTurn); }
function isAITurn() {
  const seat = G.authority ? G.turn : -1;
  return G.authority && G.phase==='playing' && G.seats[seat].is_ai;
}

function setupTribute() {
  const o = G.lastResult.finish_order;
  const pairs = [[o[3],o[0]]];
  if (o[2]%2 === o[3]%2) pairs.push([o[2],o[1]]);  // 双下：三游也向二游进贡
  // 抗贡：进贡方合计抓到两副牌全部两张大王，抗贡后由头游方先出
  const givers = [...new Set(pairs.map(p=>p[0]))];
  const bigs = givers.reduce((n,g)=> n + G.hands[g].filter(c=>rankOf(c)===16).length, 0);
  if (bigs>=2) {
    for (const g of givers) speak(G.seats[g],'resist','抗贡！抓到两个大王');
    sfx.play('tribute');
    G.tributeStarter = o[0];
    G.turn = o[0];
    broadcastTurn();
    return;
  }
  let maxRank = -1, starterGiver = -1;
  for (const [giver,receiver] of pairs) {
    // 进贡最大牌，按惯例排除红桃级牌（无百搭，大王可以进贡）
    const tribute = G.hands[giver].filter(c=>!isHeartLevel(c,G.level))
      .sort((a,b)=>rankOf(b)-rankOf(a))[0];
    if (tribute!==undefined) {
      G.tributeQueue.push({from:giver,to:receiver,card:tribute});
      if (rankOf(tribute) > maxRank) { maxRank = rankOf(tribute); starterGiver = giver; }
    }
  }
  // 单下由进贡者先出；双下由进贡牌较大的一方先出
  G.tributeStarter = starterGiver;
  nextTribute();
}
function nextTribute() {
  if (G.tributeQueue.length===0) {
    G.tribute=null; G.tributeMode='';
    if (G.tributeStarter>=0) { G.turn = G.tributeStarter; G.tributeStarter = -1; }
    broadcastTurn(); return;
  }
  G.tribute = G.tributeQueue.shift();
  G.phase = 'tribute';
  const {from,to,card} = G.tribute;
  G.subtitle = `${G.seats[from].name} → ${G.seats[to].name} 进贡`; G.subtitleTimer=2.5;
  sfx.play('tribute');
  if (G.seats[from].is_ai) { doTribute(from,card); }
  else { G.tributeMode='TRIBUTE'; G.status='请点击一张牌完成进贡（自动预选最大牌）'; }
}
function doTribute(seat, card) {
  if (!G.tribute || G.tribute.from!==seat) return;
  const hi = G.hands[seat].indexOf(card);
  if (hi<0) return;
  G.hands[seat].splice(hi,1);
  G.hands[G.tribute.to].push(card);
  G.hands[G.tribute.to].sort(cmpCard);
  G.tribute.phase='return';
  G.tributeMode='';
  speak(G.seats[G.tribute.to],'return','还你一张，客气啦');
  if (G.seats[G.tribute.to].is_ai) {
    const ret = returnPick(G.tribute.to);
    doReturn(G.tribute.to, ret);
  } else {
    G.tributeMode='RETURN'; G.status='请点击一张 ≤10 的牌还贡';
  }
  syncCounts();
}
function returnPick(seat) {
  const low = G.hands[seat].filter(c=>rankOf(c)<=10).sort(cmpCard);
  return low.length ? low[0] : [...G.hands[seat]].sort(cmpCard)[0];
}
function doReturn(seat, card) {
  if (!G.tribute || G.tribute.to!==seat) return;
  const hi = G.hands[seat].indexOf(card);
  if (hi<0) return;
  G.hands[seat].splice(hi,1);
  G.hands[G.tribute.from].push(card);
  G.hands[G.tribute.from].sort(cmpCard);
  G.tributeMode=''; G.tribute=null; G.phase='playing';
  syncCounts(); nextTribute();
}

function visualPlay(seat, cards, interp) {
  // 打出的牌统一按点数从小到大排序展示
  const sorted = cards.slice().sort(cmpCard);
  G.played[seat] = {cards:sorted, interp};
  G.banner = describe(interp);
  const pos = seat===0?[480,330]:seat===1?[680,250]:seat===2?[480,170]:[280,250];
  const t = interp.type;
  if (t===T.JOKER_BOMB) fx.effect('joker',pos[0],pos[1]);
  else if (t===T.FLUSH_STRAIGHT) fx.effect('flush',pos[0],pos[1]);
  else if (t===T.BOMB) fx.effect('bomb',pos[0],pos[1]);
  else fx.effect('play',pos[0],pos[1]);
}
G.played = [null,null,null,null];

function applyPlay(seat, cards, fromNet=false) {
  if (G.phase!=='playing' || seat!==G.turn) return false;
  cards = cards.slice().sort(cmpCard);
  const interp = validatePlay(cards, G.last, G.level);
  if (!interp) return false;
  for (const c of cards) {
    const i = G.hands[seat].indexOf(c);
    if (i>=0) G.hands[seat].splice(i,1);
  }
  G.last = interp; G.owner = seat; G.passRun = 0;
  visualPlay(seat, cards, interp);
  speak(G.seats[seat], voiceLine(interp), describe(interp));
  if (!fromNet && G.authority) bcSend({t:'play', seat, cards, interp, from_authority:true});
  const rem = G.hands[seat].length;
  // 报牌：出完一手牌后剩余 10 张及以下
  if (rem>0 && rem<=10) {
    G.reported[seat] = true;
    const line = `${G.seats[seat].name} 报牌：还剩 ${rem} 张`;
    sfx.speak(G.seats[seat].voice_id, 'report', line, G.seats[seat].gender,
      t => { G.subtitle=t; G.subtitleTimer=2.6; });
    if (G.authority) bcSend({t:'reported', seat, remaining:rem, from_authority:true});
  }
  if (rem===0) {
    G.finishOrder.push(seat);
    // 一对玩家（同队两人）出完立即结束本局；否则保留 G.last / G.owner 让余下各家继续压牌
    syncCounts();
    if (pairFinished(G.finishOrder)) { finishRound(); return true; }
  }
  G.turn = nextActive(seat);
  syncCounts();
  if (G.authority) broadcastTurn();
  return true;
}
function applyPass(seat, fromNet=false) {
  if (G.phase!=='playing' || seat!==G.turn || !G.last) return false;
  G.played[seat] = null;
  G.banner = `${G.seats[seat].name} 不出`;
  sfx.play('pass'); speak(G.seats[seat],'pass','不要');
  if (!fromNet && G.authority) bcSend({t:'pass', seat, from_authority:true});
  G.passRun++;
  let need = 0;
  for (let s=0;s<4;s++) if (!G.finishOrder.includes(s) && s!==G.owner) need++;
  if (G.passRun>=need) {
    const nextLead = nextLeaderAfterAllPass();
    G.last=null; G.owner=-1; G.passRun=0; G.turn=nextLead;
  } else G.turn = nextActive(seat);
  if (G.authority) broadcastTurn();
  return true;
}
function nextLeaderAfterAllPass() {
  if (G.owner<0) return nextActive(G.turn);
  if (!G.finishOrder.includes(G.owner)) return G.owner;  // 最后出牌者领出下一圈
  {  // 出完最后一手且余下各家均不压：搭档接风（借风）领出
    const partner = (G.owner+2)%4;
    if (!G.finishOrder.includes(partner)) {
      const line = `${G.seats[partner].name} 借风出牌（${G.seats[G.owner].name} 走完无人压）`;
      sfx.speak(G.seats[partner].voice_id, 'borrow', line, G.seats[partner].gender,
        t => { G.subtitle=t; G.subtitleTimer=2.6; });
      if (G.authority) bcSend({t:'borrow', seat:partner, from_seat:G.owner, from_authority:true});
      return partner;
    }
  }
  return nextActive(G.owner);
}
function nextActive(from) {
  for (let k=1;k<=4;k++) { const s=(from+k)%4; if (!G.finishOrder.includes(s)) return s; }
  return from;
}
function tributeHint(o) {
  const dbl = (o[2]%2 === o[3]%2);
  const lines = [];
  lines.push(`${G.seats[o[3]].name} → ${G.seats[o[0]].name} 进贡最大牌`);
  if (dbl) lines.push(`${G.seats[o[2]].name} → ${G.seats[o[1]].name} 进贡最大牌`);
  lines.push(dbl?'双下：两张贡牌较大者先出':'单下：进贡者先出');
  lines.push('若进贡方合计抓到两张大王可抗贡；红桃级牌不进贡');
  return {double_down:dbl, lines};
}
function pairFinished(order) {
  return (order.includes(0) && order.includes(2)) || (order.includes(1) && order.includes(3));
}
function completeOrder() {
  const o = G.finishOrder.slice();
  const rest = [0,1,2,3].filter(s=>!o.includes(s))
    .sort((a,b)=> (G.hands[a].length - G.hands[b].length) || (a-b));
  return o.concat(rest);
}
function finishRound() {
  G.phase='round_end';
  const o = completeOrder();
  G.finishOrder = o.slice();
  const remaining = G.hands.map(h=>h.slice().sort(cmpCard));
  const winner = o[0]%2;
  let partnerPos = 99;
  for (let i=1;i<4;i++) if (o[i]%2===winner) { partnerPos=i+1; break; }
  // 头游+二游 +3；头游+三游 +2；头游+末游 +1；打 A 时仅双下可过 A
  const baseGain = partnerPos===2?3:partnerPos===3?2:1;
  const old = G.level;
  let passedA = false;
  if (old >= 14) passedA = (partnerPos === 2);
  else G.level = Math.min(14, G.level + baseGain);
  const gained = G.level - old;
  G.lastResult = {finish_order:o, winner_team:winner, levels_gained:gained,
    base_gain:baseGain, old_level:old, new_level:G.level, passed_a:passedA,
    remaining:remaining};
  G.result = {
    finish_order:o, winner_team:winner, levels_gained:gained,
    base_gain:baseGain, old_level:old, new_level:G.level,
    passed_a:passedA, round_no:G.roundNo, tribute:tributeHint(o),
    remaining:remaining
  };
  G.resultStage = passedA ? 'won' : 'summary';
  G.status = `第 ${G.roundNo} 局结束`;
  fx.effect(passedA?'win':'levelup', 480, 220);
  speak(G.seats[G.localSeat], winner===G.localSeat%2?'win':'lose', `第 ${G.roundNo} 局结束`);
  if (passedA) G.phase='match_end';
  if (G.authority) bcSend({t:'result', result:G.result, from_authority:true});
}
function resultContinue() {
  if (G.resultStage!=='summary' || !G.authority) return;
  G.resultStage='levelup'; sfx.play('select');
}
function resultBack() {
  if (G.resultStage!=='levelup' || !G.authority) return;
  G.resultStage='summary'; sfx.play('hover');
}
function resultConfirmNext() {
  if (G.resultStage!=='levelup' || !G.authority) return;
  G.resultStage=''; G.roundNo++; sfx.play('play'); startRound();
}
function resultRematch() {
  if (G.resultStage!=='won' || !G.authority) return;
  G.resultStage=''; G.level=2; G.roundNo=1; G.lastResult=null; G.result=null;
  sfx.play('play'); startMatch({seats:G.seats.map(s=>({...s}))});
}
function resultEnd() {
  G.resultStage=''; G.result=null; G.phase='idle';
  if (G.bc) { bcSend({t:'back', from_authority:true}); G.bc.close(); G.bc=null; }
  G.scene='lobby'; sfx.play('hover');
}
function removeCards(hand, cards) {
  const out = hand.slice();
  for (const c of cards) { const i=out.indexOf(c); if (i>=0) out.splice(i,1); }
  return out;
}

/* ---------- 玩家操作 ---------- */
function toggleSelect(id) {
  if (G.tributeMode) { onTributeClick(id); return; }
  if (!canAct()) return;
  const i = G.selected.indexOf(id);
  if (i>=0) G.selected.splice(i,1); else G.selected.push(id);
  sfx.play('select');
  fx.burst(480,455,COL.gold,5,70);
  G.status = G.selected.length ? selectedTip() : `当前打 ${G.level} · 无百搭 · 级牌最大`;
}
function selectedTip() {
  const arr = analyze(G.selected, currentLevel());
  if (!arr.length) return '当前选择：不成牌型';
  return '当前选择：' + arr.slice(0,3).map(describe).join(' / ');
}
function onTributeClick(id) {
  if (G.tributeMode==='TRIBUTE') doTribute(G.localSeat, id);
  else doReturn(G.localSeat, id);
  G.selected = [];
}
function playerPlay() {
  if (!canAct() || !G.selected.length) return;
  if (G.authority) {
    if (!applyPlay(G.localSeat, G.selected.slice())) { G.status='牌型不合法或压不过上家！'; sfx.play('pass'); return; }
  } else {
    bcSend({t:'play', seat:G.localSeat, cards:G.selected.slice()});
  }
  G.selected = []; G.status='';
}
function playerPass() {
  if (!canAct()) return;
  if (G.authority) applyPass(G.localSeat);
  else bcSend({t:'pass', seat:G.localSeat});
  G.selected = []; G.status='';
}
function playerHint() {
  if (!canAct()) return;
  const ctx = {level:currentLevel(), seat:G.localSeat, style:G.seats[G.localSeat].style,
    counts:G.counts, finished:G.finished, last_owner:G.owner};
  const mv = aiDecide(myHand(), currentLast(), ctx);
  if (!mv.cards.length) { G.status='AI 建议：不出'; sfx.play('pass'); return; }
  G.selected = mv.cards.slice();
  G.status = 'AI 建议：' + describe(mv.interp);
  sfx.play('select');
}
function playerSort() { G.sortMode=(G.sortMode+1)%2; sfx.play('hover'); }

/* ---------- 渲染：大厅 ---------- */
function renderLobby() {
  ctx.fillStyle=COL.ink; ctx.fillRect(0,0,960,540);
  for (let x=0;x<960;x+=32) { ctx.fillStyle='#0F0F27'; ctx.fillRect(x,0,16,540); }
  pixelText(ctx,'GUANDAN PIXEL',32,12,4,COL.gold);
  text(ctx,'掼 蛋 像 素 局',34,64,22,COL.cyan);
  panel(ctx,28,90,270,404,COL.panelHi,nailBg(true),true);
  text(ctx,'对战模式',42,110,18,COL.gold);
  const modes=[['solo','单人 · AI 牌桌'],['lan','局域网对战'],['internet','互联网对战']];
  modes.forEach(([k,label],i)=>{
    drawBtn(42,136+i*48,242,38,label,k===G.mode?COL.gold:COL.cyan,()=>{G.mode=k;sfx.play('select');});
  });
  if (G.mode!=='solo') {
    drawBtn(42,290,116,30,'创建房间',COL.gold,()=>{G.isHost=true;G.status='已切换为房主';sfx.play('select');});
    drawBtn(164,290,116,30,'加入房间',COL.cyan,()=>{G.isHost=false;G.status='已切换为加入者';sfx.play('select');});
    text(ctx,G.mode==='lan'?'房主 IP / 端口':'中继地址',42,338,12,COL.cream);
    inputBox(42,348,242,26,G.mode==='lan'?G.addr:G.relay,v=>G.mode==='lan'?G.addr=v:G.relay=v);
    if (G.mode==='internet') {
      text(ctx,'房间码',42,382,12,COL.cream);
      inputBox(42,392,242,26,G.roomCode,v=>{ G.roomCode=v.toUpperCase(); return G.roomCode; });
    }
    text(ctx,'提示：浏览器原型通过「房间码 + 同浏览器多标签」演示联机；',42,442,11,COL.pink);
    text(ctx,'跨设备真实对战请使用随附 Godot 工程的中继服务器。',42,458,11,COL.pink);
  } else {
    text(ctx,'本机开局：3 个 AI 自动出牌',42,316,12,COL.cyan);
    text(ctx,'可改 AI 名字、头像、性别与性格',42,340,12,COL.cream);
    text(ctx,'可自由切换真人 / AI 数量',42,362,12,COL.cream);
    text(ctx,'逆时针出牌 · 一对玩家出完即结束本局',42,384,12,COL.cream);
    text(ctx,`当前打 ${G.level} · 无百搭 · 大王＞小王＞级牌＞A`,42,418,12,COL.pink);
    text(ctx,'两副 108 张 · 十种牌型 · 进贡',42,438,12,COL.pink);
  }
  panel(ctx,314,90,618,404,COL.panelHi,nailBg(true),true);
  text(ctx,'座位与 AI 配置（可改名字 / 点头像换装）',328,110,18,COL.gold);
  for (let i=0;i<4;i++) {
    const x=326+i*149, y=134, s=G.seats[i];
    panel(ctx,x,y,142,300,i===G.localSeat?COL.gold:COL.panelHi,'rgba(18,18,42,0.96)');
    const pos=['本座','下家','对家','上家'][i];
    text(ctx,`座位 ${i+1} · ${pos}`,x+8,y+16,12,COL.gold);
    drawAvatar(ctx,IMG.avatars,s.avatar,x+39,y+30,64,G.avatarImgs[i]||null);
    // 右下角换装角标，点击头像循环切换 6 款内置头像（并还原内置头像）
    ctx.fillStyle='#0F0F27'; ctx.fillRect(x+89,y+79,14,14);
    ctx.fillStyle=COL.cyan; ctx.fillRect(x+89,y+79,14,2); ctx.fillRect(x+89,y+79,2,14);
    ctx.fillRect(x+93,y+85,7,2); ctx.fillRect(x+98,y+83,2,2);
    hitboxes.push({x:x+39,y:y+30,w:64,h:64,onClick:()=>{
      s.avatar=(s.avatar+1)%6; s.customAvatar=''; delete G.avatarImgs[i]; sfx.play('select');
    }});
    inputBox(x+10,y+104,122,26,s.name,v=>{ s.name=v.slice(0,10); return s.name; },10);
    drawBtn(x+10,y+140,58,28,s.gender==='male'?'男':'女',COL.pink,()=>{
      s.gender = s.gender==='male'?'female':'male'; applyVoice(s); sfx.play('select');
      speak(s,'play','我出牌');
    });
    drawBtn(x+74,y+140,58,28,s.is_ai?'AI':'真人',COL.cyan,()=>{s.is_ai=!s.is_ai;sfx.play('select');});
    const styleName={steady:'稳健',aggressive:'激进',bomber:'炸弹狂'}[s.style];
    drawBtn(x+10,y+176,122,28,`性格：${styleName}`,s.is_ai?COL.panelHi:'#444566',()=>{
      const arr=['steady','aggressive','bomber']; s.style=arr[(arr.indexOf(s.style)+1)%3];
      applyVoice(s); sfx.play('hover');
    },!s.is_ai);
    text(ctx,`配音：${s.gender==='female'?'女声·晓晓/晓伊':'男声·云希/云健'}`,x+10,y+224,11,COL.cyan);
    text(ctx,s.customAvatar?'自定义本地头像 · 点头像还原':`${s.is_ai?'AI 自动出牌':'由开局人操作'} · 内置 ${s.avatar+1}/6`,x+10,y+250,11,COL.pink);
    drawBtn(x+10,y+272,122,22,s.customAvatar?'更换本地图片 ↑':'上传本地图片 ↑',COL.cyan,()=>{
      G.uploadSeat=i; const f=document.getElementById('avatarFile'); if(f) f.click();
    });
  }
  const aiN=G.seats.filter(s=>s.is_ai).length;
  text(ctx,`当前配置：${4-aiN} 真人 + ${aiN} AI（可全部设为 AI 观战）`,328,452,13,COL.pink);
  drawBtn(314,500,220,40,'开 始 牌 局',COL.gold,()=>onStart());
  drawBtn(842,500,90,40,'退出',COL.panelHi,()=>window.close());
  text(ctx,(G.status||'提示：点头像换内置款，或上传本地图片').slice(0,24),32,514,12,COL.cream);
}
function nailBg(light) { return light ? 'rgba(16,16,38,0.97)' : 'rgba(20,20,46,0.96)'; }
function applyVoice(s) {
  const male = s.gender==='male';
  // 仅切换配音，不覆盖玩家手动选择或上传的头像
  s.voice_id = male ? (s.style==='steady'?'male_a':'male_b') : (s.style==='bomber'?'female_b':'female_a');
}
function inputBox(x,y,w,h,val,onChange,maxLen=16) {
  const active = G.editing && G.editing.x===x && G.editing.y===y;
  panel(ctx,x,y,w,h,active?COL.gold:'#4E508A','rgba(10,10,28,0.95)');
  // 编辑中由原生 input 覆盖层显示文字与真实光标，这里只画底框
  if (!active) text(ctx,(val||''),x+6,y+h/2,12,COL.cream,'left',false);
  hitboxes.push({x,y,w,h,onClick:()=>{
    if (G.editing && G.editing.x===x && G.editing.y===y) return;
    startEdit(x,y,w,h,val||'',onChange,maxLen);
  }});
}
/* 打开原生输入：获得真实光标并支持中文输入法 */
function startEdit(x,y,w,h,val,onChange,maxLen) {
  G.editing={x,y,w,h,val:val||'',orig:val||'',onChange,maxLen};
  txt.maxLength = maxLen;
  txt.value = val||'';
  txtGuard = true;
  txt.style.display='block';
  syncTextInput();
  txt.focus();
  try { txt.setSelectionRange(txt.value.length, txt.value.length); } catch(e) {}
  sfx.play('hover');
}
/* 把编辑框坐标换算到屏幕坐标，实时跟随画布缩放 */
function syncTextInput() {
  const ed = G.editing;
  if (!ed) { txt.style.display='none'; return; }
  const r = canvas.getBoundingClientRect();
  const sc = r.width/960;
  txt.style.left   = (r.left + ed.x*sc) + 'px';
  txt.style.top    = (r.top  + ed.y*sc) + 'px';
  txt.style.width  = (ed.w*sc) + 'px';
  txt.style.height = (ed.h*sc) + 'px';
  txt.style.fontSize = (12*sc) + 'px';
  txt.style.lineHeight = (ed.h*sc) + 'px';
  txt.style.paddingLeft = (6*sc) + 'px';
  txt.style.letterSpacing = '0px';
}
/* 提交：onChange 返回最终值，便于做大小写/截断等规范化 */
function commitEdit() {
  const ed = G.editing;
  if (!ed) return;
  G.editing = null;
  txtGuard = true;
  txt.blur();
  txt.style.display='none';
  let out = ed.val;
  try { out = ed.onChange(ed.val); } catch(e) {}
  if (out !== undefined && out !== null) ed.val = out;
}
function cancelEdit() {
  const ed = G.editing;
  if (!ed) return;
  G.editing = null;
  txtGuard = true;
  txt.blur();
  txt.style.display='none';
  try { ed.onChange(ed.orig); } catch(e) {}
}
txt.addEventListener('input', () => {
  const ed = G.editing;
  if (!ed) return;
  ed.val = txt.value;
  let out = ed.val;
  try { out = ed.onChange(ed.val); } catch(e) {}
  if (out !== undefined && out !== null) { ed.val = out; if (out !== txt.value) txt.value = out; }
});
txt.addEventListener('keydown', e => {
  if (e.key==='Enter') { e.preventDefault(); commitEdit(); }
  else if (e.key==='Escape') { e.preventDefault(); cancelEdit(); }
  else if (e.isComposing) return;
  e.stopPropagation();
});
txt.addEventListener('blur', () => { if (!txtGuard && G.editing) commitEdit(); txtGuard = false; });
function onStart() {
  sfx.play('play');
  const cfg = {seats:G.seats.map(s=>({...s}))};
  if (G.mode==='solo') { G.authority=true; G.localSeat=0; if(G.bc){G.bc.close();G.bc=null;} startMatch(cfg); }
  else if (G.isHost) { openRoom(); startMatch(cfg); }
  else { G.scene='table'; G.authority=false; joinRoom(); }
}

/* ---------- 渲染：牌桌 ---------- */
function renderTable() {
  // 桌面纹理
  ctx.imageSmoothingEnabled=false;
  if (IMG.ui.complete) for (let y=36;y<540;y+=32) for (let x=0;x<960;x+=32)
    ctx.drawImage(IMG.ui,64,32,32,32,x,y,32,32);
  // 星尘
  ctx.fillStyle='rgba(255,209,102,0.18)';
  for (const st of G.starField) ctx.fillRect(Math.floor(st.x),Math.floor(st.y),2,2);
  // 中央椭圆像素桌
  for (let r=0;r<6;r++) {
    const rw=560-r*14, rh=290-r*8;
    ctx.fillStyle=`rgb(${20+r*3},${21+r*3},${50+r*4})`;
    ctx.fillRect(480-rw/2,276-rh/2,rw,rh);
  }
  panel(ctx,170,148,620,212,COL.goldDk,'rgba(14,14,34,0.85)');

  // 顶栏
  ctx.fillStyle='rgba(10,10,28,0.98)'; ctx.fillRect(0,0,960,36);
  text(ctx,`掼蛋像素局 | 逆时针 | 第 ${G.roundNo} 局 | 级牌 ${RANK_CHARS[G.level]} | ${G.authority?(G.mode==='solo'?'单机 AI 桌':'房主权威'):'联机客户端'}`,14,18,14,COL.gold);
  drawBtn(668,5,72,26,sfx.voiceOn?'配音:开':'配音:关',COL.cyan,()=>{sfx.voiceOn=!sfx.voiceOn;});
  drawBtn(746,5,72,26,sfx.sfxOn?'音效:开':'音效:关',COL.cyan,()=>{sfx.sfxOn=!sfx.sfxOn;});
  drawBtn(824,5,72,26,sfx.bgmOn?'BGM:开':'BGM:关',COL.cyan,()=>{sfx.toggleBgm();});
  drawBtn(900,5,54,26,'大厅',COL.panelHi,()=>{G.scene='lobby';G.phase='idle';if(G.bc){G.bc.close();G.bc=null;}});

  // 四座位
  const rects=[[10,400,150,128],[802,128,148,116],[390,42,180,100],[10,128,148,116]];
  const activeSeat=G.turn;
  for (let i=0;i<4;i++) {
    const [x,y,w,h]=rects[i], s=G.seats[i];
    const on = activeSeat===i && G.phase==='playing';
    panel(ctx,x,y,w,h,on?COL.gold:COL.panelHi,'rgba(16,16,38,0.96)');
    drawAvatar(ctx,IMG.avatars,s.avatar,x+7,y+10,48,G.avatarImgs[i]||null);
    if (G.finished[i]) {
      ctx.fillStyle='rgba(18,12,30,0.45)'; ctx.fillRect(x+7,y+10,48,48);
      drawTeaBadge(ctx,x+5,y+40,52,18);
    }
    const tx=x+61;
    text(ctx,s.name,tx,y+20,12,COL.cream,'left');
    text(ctx,`${s.gender==='male'?'男':'女'}·${s.is_ai?'AI':'你'}`,tx,y+40,10,COL.cyan,'left');
    text(ctx,G.finished[i]?'喝茶 · 已完牌':(G.reported[i]?`报牌 ${G.counts[i]} 张`:`${G.counts[i]} 张`),
      tx,y+58,11,G.finished[i]?COL.gold:(G.reported[i]?COL.gold:COL.pink),'left');
    if (G.played[i]) text(ctx,describe(G.played[i].interp),x+7,y+92,10,COL.gold,'left');
  }

  // 四方位出牌 fan（56x80，比原来大两倍）
  const fanRects=[[330,276,300,80],[640,204,140,80],[330,156,300,80],[180,204,140,80]];
  for (let i=0;i<4;i++) {
    const p=G.played[i]; if (!p) continue;
    const [fx0,fy0,fw,fh]=fanRects[i];
    const cards=p.cards.slice(0,10), cw=56, ch=80;
    const gap=Math.min(40,(fw-cw)/Math.max(1,cards.length-1));
    const sx=fx0+(fw-(gap*(cards.length-1)+cw))/2, sy=fy0+(fh-ch)/2;
    cards.forEach((c,k)=>drawCard(ctx,IMG.cards,c,sx+k*gap,sy,cw,ch));
  }
  // 局末：把未打完的牌直接展示在对应座位的出牌区（结算弹窗内另有完整列表）
  if (G.resultStage && G.result && G.result.remaining) {
    const fanRects2=[[330,276,300,80],[640,204,140,80],[330,156,300,80],[180,204,140,80]];
    for (let i=0;i<4;i++) {
      const cs=(G.result.remaining[i]||[]).slice().sort(cmpCard).slice(0,10);
      if (!cs.length) continue;
      const [fx0,fy0,fw,fh]=fanRects2[i], cw=56, ch=80;
      const gap=Math.min(40,(fw-cw)/Math.max(1,cs.length-1));
      const sx=fx0+(fw-(gap*(cs.length-1)+cw))/2, sy=fy0+(fh-ch)/2;
      cs.forEach((c,k)=>drawCard(ctx,IMG.cards,c,sx+k*gap,sy,cw,ch));
    }
  }
  text(ctx,G.banner,480,246,17,COL.gold,'center');
  if (G.tributeMode && G.tribute) {
    const p = G.tributeMode==='TRIBUTE' ? G.seats[G.tribute.from].name : G.seats[G.tribute.to].name;
    text(ctx,`${p}：${G.tributeMode==='TRIBUTE'?'请点击一张牌进贡':'请点击一张 ≤10 的牌还贡'}`,480,268,13,COL.gold,'center');
  } else {
    text(ctx,G.subtitleTimer>0?G.subtitle:`当前打 ${G.level} · 无百搭 · 级牌最大`,480,268,13,G.subtitleTimer>0?COL.cream:COL.pink,'center');
  }

  // 操作按钮
  const act=canAct();
  drawBtn(176,364,86,30,'整理 [S]',COL.panelHi,playerSort,!act);
  drawBtn(270,364,104,30,'提示 [Enter]',COL.cyan,playerHint,!act);
  drawBtn(382,364,100,30,'不出 [Esc]',COL.pink,playerPass,!act || !currentLast());
  drawBtn(490,364,116,30,'出牌 [Space]',COL.gold,playerPlay,!act || !G.selected.length);
  text(ctx,G.status,620,379,12,COL.cyan);

  // 手牌托盘：80x112 大牌重叠排布，露出区完整显示左上角大点数与花色
  panel(ctx,168,400,784,132,COL.goldDk,'rgba(12,12,30,0.95)');
  const hand=myHand();
  hand.sort((a,b)=> G.sortMode===0 ? cmpCard(a,b) : ((suitOf(a)-suitOf(b))||cmpCard(a,b)));
  const cw=80, ch=112, startX=176;
  const gap = hand.length>1 ? Math.min(64,(760-cw)/(hand.length-1)) : 64;
  hand.forEach((c,i)=>{
    const x=startX+i*gap;
    const hw = i===hand.length-1 ? cw : gap;
    hitboxes.push({x,y:394,w:hw,h:134,onClick:()=>toggleSelect(c)});
  });
  hand.forEach((c,i)=>{
    if (!G.selected.includes(c))
      drawCard(ctx,IMG.cards,c,startX+i*gap,412,cw,ch,false);
  });
  hand.forEach((c,i)=>{
    if (G.selected.includes(c))
      drawCard(ctx,IMG.cards,c,startX+i*gap,412,cw,ch,true);
  });

  fx.draw(ctx);
  if (G.resultStage && G.result) renderResultModal();
}

/* ---------- 结算 / 升级确认弹窗 ---------- */
function renderResultModal() {
  const r = G.result, t = r.tribute;
  hitboxes = [];
  ctx.fillStyle = 'rgba(6,6,18,0.84)'; ctx.fillRect(0,0,960,540);
  panel(ctx,100,28,760,484,COL.gold,'rgba(18,18,42,0.99)',true);
  const title = G.resultStage==='levelup' ? '升级确认' : (r.passed_a?'过 A 获胜！':`第 ${r.round_no} 局结算`);
  text(ctx,title,480,64,22,COL.gold,'center');

  if (G.resultStage==='levelup') {
    const winTeam = r.winner_team===G.localSeat%2 ? '我方' : '对方';
    text(ctx,`头游：${G.seats[r.finish_order[0]].name}（${winTeam}）`,480,108,15,COL.cyan,'center');
    text(ctx,`本局升级：${RANK_CHARS[r.old_level]} → ${RANK_CHARS[r.new_level]}（升 ${r.levels_gained} 级）`,480,156,18,COL.cream,'center');
    panel(ctx,220,196,520,150,COL.panelHi,'rgba(12,12,30,0.96)',true);
    text(ctx,`下一局打 ${RANK_CHARS[r.new_level]}`,480,240,24,COL.gold,'center');
    text(ctx,t.double_down?'双下 · 两人进贡':'单下 · 末游进贡',480,280,14,COL.pink,'center');
    text(ctx,t.lines[0],480,304,12,COL.cream,'center');
    if (t.double_down) text(ctx,t.lines[1],480,324,12,COL.cream,'center');
    drawBtn(250,446,200,40,'确认，开始下一局',COL.gold,resultConfirmNext,!G.authority);
    drawBtn(510,446,200,40,'返回结算',COL.panelHi,resultBack,!G.authority);
    if (!G.authority) text(ctx,'等待房主确认后自动进入下一局',480,430,12,COL.pink,'center');
    return;
  }

  const ranks=['头游','二游','三游','末游'];
  const rankCols=[COL.gold,COL.cyan,COL.green,COL.pink];
  for (let i=0;i<4;i++) {
    const sIdx=r.finish_order[i], s=G.seats[sIdx], ry=98+i*36;
    drawAvatar(ctx,IMG.avatars,s.avatar,184,ry-14,30,G.avatarImgs[sIdx]||null);
    if (i<3) {
      ctx.fillStyle='rgba(18,12,30,0.45)'; ctx.fillRect(184,ry-14,30,30);
      drawTeaBadge(ctx,182,ry+2,34,14);
    }
    text(ctx,ranks[i],232,ry+4,14,rankCols[i],'left');
    text(ctx,s.name,292,ry+4,13,COL.cream,'left');
    text(ctx,sIdx%2===r.winner_team?'头游队':'对方队',418,ry+4,12,COL.cyan,'left');
    text(ctx,i<3?'喝茶 · 已完牌':'未走完 · 亮出余牌',528,ry+4,12,i<3?COL.gold:COL.shadow,'left');
  }

  // 未打出的牌：按座位逐行展示，升序排列，像素牌面缩略图
  panel(ctx,120,236,720,108,COL.panelHi,'rgba(12,12,30,0.96)',true);
  text(ctx,'未打出的牌（按点数升序）',132,252,12,COL.gold,'left');
  let row = 0;
  const rem = r.remaining || [];
  for (let s=0;s<4;s++) {
    const cs = rem[s] || [];
    if (!cs.length) continue;
    const ry = 266 + row*34;
    text(ctx,`${G.seats[s].name} · 剩 ${cs.length} 张`,132,ry+24,11,COL.pink,'left');
    cs.slice().sort(cmpCard).forEach((c,k)=>{
      const cx = 250 + k*22;
      if (cx+24>830) return;
      const idx = atlasIndex(c);
      ctx.imageSmoothingEnabled=false;
      ctx.drawImage(IMG.cards,(idx&7)*80,(idx>>3)*112,80,112,Math.floor(cx),Math.floor(ry),24,34);
    });
    row++;
  }
  if (row===0) text(ctx,'四家均已出完',132,292,12,COL.cream,'left');

  if (r.passed_a) {
    text(ctx,`${r.winner_team===G.localSeat%2?'我方':'对方'}打过 A，赢得整场！`,480,380,16,COL.gold,'center');
    drawBtn(250,446,200,40,'再来一场',COL.gold,resultRematch,!G.authority);
    drawBtn(510,446,200,40,'结束',COL.panelHi,resultEnd);
    return;
  }
  panel(ctx,120,350,720,86,COL.panelHi,'rgba(12,12,30,0.96)',true);
  text(ctx,'下一局进贡提示',132,366,12,COL.gold,'left');
  t.lines.forEach((ln,k)=>text(ctx,ln,132,386+k*15,11,k===3?COL.pink:COL.cream,'left'));
  drawBtn(250,446,200,40,'继续',COL.gold,resultContinue,!G.authority);
  drawBtn(510,446,200,40,'结束',COL.panelHi,resultEnd);
  if (!G.authority) text(ctx,'等待房主点击继续',480,430,12,COL.pink,'center');
}

/* ---------- 主循环 ---------- */
let lastTs = 0;
function loop(ts) {
  const dt = Math.min(0.05,(ts-lastTs)/1000 || 0.016); lastTs=ts;
  G.time = ts/1000;
  fx.update(dt);
  if (G.subtitleTimer>0) G.subtitleTimer-=dt;
  if (G.scene==='table' && G.authority && isAITurn()) {
    G.aiTimer-=dt;
    if (G.aiTimer<=0) {
      G.aiTimer=0.85;
      const seat=G.turn;
      const ctxAI={level:G.level,seat,style:G.seats[seat].style,counts:G.counts,
        finished:G.finished,last_owner:G.owner};
      const mv=aiDecide(G.hands[seat],G.last,ctxAI);
      if (!mv.cards.length) applyPass(seat); else applyPlay(seat,mv.cards);
    }
  } else if (G.scene==='table') G.aiTimer=0.85;
  ctx.save();
  if (fx.shake>0.2) ctx.translate((Math.random()*2-1)*fx.shake,(Math.random()*2-1)*fx.shake);
  hitboxes=[];
  if (G.scene==='lobby') renderLobby(); else renderTable();
  ctx.restore();
  if (G.editing) syncTextInput();
  requestAnimationFrame(loop);
}
requestAnimationFrame(loop);

/* ---------- 输入 ---------- */
function pointerPos(e) {
  const r=canvas.getBoundingClientRect();
  return {x:(e.clientX-r.left)*960/r.width, y:(e.clientY-r.top)*540/r.height};
}
canvas.addEventListener('mousemove', e => {
  const p=pointerPos(e);
  hoverId = hitboxes.find(h=>p.x>=h.x&&p.x<=h.x+h.w&&p.y>=h.y&&p.y<=h.y+h.h) || null;
});
canvas.addEventListener('click', e => {
  const p=pointerPos(e);
  const h=[...hitboxes].reverse().find(b=>p.x>=b.x&&p.x<=b.x+b.w&&p.y>=b.y&&p.y<=b.y+b.h);
  if (G.editing && (!h || h.x!==G.editing.x || h.y!==G.editing.y)) commitEdit();
  if (h) h.onClick();
});
window.addEventListener('keydown', e => {
  if (G.editing) return;   // 编辑态由原生 input 处理（含中文输入法）
  if (G.scene!=='table' || G.resultStage) return;
  if (e.code==='Space') { e.preventDefault(); playerPlay(); }
  else if (e.code==='Enter') playerHint();
  else if (e.code==='Escape') playerPass();
  else if (e.key==='s'||e.key==='S') playerSort();
});

/* ---------- 本地图片上传为像素头像 ---------- */
const avatarFileInput = document.getElementById('avatarFile');
if (avatarFileInput) {
  avatarFileInput.addEventListener('change', e => {
    const file = e.target.files && e.target.files[0];
    const seatIdx = G.uploadSeat;
    avatarFileInput.value = '';
    if (!file || seatIdx < 0) return;
    const reader = new FileReader();
    reader.onload = () => {
      const img = new Image();
      img.onload = () => pixelizeAvatar(img, (url, pxImg) => {
        const s = G.seats[seatIdx];
        s.customAvatar = url;
        G.avatarImgs[seatIdx] = pxImg;
        G.status = `${s.name}：已上传本地头像（32×32 像素化）`;
        sfx.play('select');
      });
      img.onerror = () => { G.status = '图片读取失败，请换一张 PNG/JPG'; sfx.play('pass'); };
      img.src = reader.result;
    };
    reader.onerror = () => { G.status = '图片读取失败'; sfx.play('pass'); };
    reader.readAsDataURL(file);
  });
}
