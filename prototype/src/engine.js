/* 掼蛋规则引擎 + AI（与 Godot rules.gd / ai_player.gd 同构，无百搭版）
 * 牌点强度：大王 22 > 小王 21 > 级牌 20 > A 14 > K 13 > ... > 2
 * 十种牌型：单张 / 对子 / 三同张 / 三带对 / 三连对 / 钢板 / 顺子(恰好5张)
 *          / 炸弹(4张及以上) / 同花顺(恰好5张) / 四大天王(4张王)
 * A 可作最小牌：A2345 / AA2233 / AAA222，也可接 K 后：10JQKA / QQKKAA / KKKAAA
 * 大小链：四大天王 > 6+张炸弹 > 5张同花顺 > 5张炸弹 > 4张炸弹 > 7种普通牌型
 */
const T = { NONE:0, SINGLE:1, PAIR:2, TRIPLE:3, FULL_HOUSE:4, DOUBLE_TRIPLE:5,
            STEEL_PLATE:6, STRAIGHT:7, BOMB:8, FLUSH_STRAIGHT:9, JOKER_BOMB:10 };
const SJ = 512, BJ = 513;
const POWER_LEVEL = 20, POWER_SMALL = 21, POWER_BIG = 22;
const RANK_CHARS = ['0','0','2','3','4','5','6','7','8','9','10','J','Q','K','A'];
const SUIT_CHARS = ['S','H','C','D'];
const TYPE_NAMES = {1:'单张',2:'对子',3:'三同张',4:'三带对',5:'三连对',6:'钢板',
                    7:'顺子',8:'炸弹',9:'同花顺',10:'四大天王'};
/* 顺子类牌型的合法逻辑序列：1 代表 A 当最小牌（实际牌点 14），其余为常规牌点
 * 完整覆盖 2..10 起点：顺子 A2345/23456/34567/.../10JQKA
 *                      三连对 AA2233/223344/334455/.../QQKKAA
 *                      钢板 AAA222/222333/333444/.../KKKAAA */
const STRAIGHT_SEQS = [[1,2,3,4,5],[2,3,4,5,6],[3,4,5,6,7],[4,5,6,7,8],[5,6,7,8,9],
  [6,7,8,9,10],[7,8,9,10,11],[8,9,10,11,12],[9,10,11,12,13],[10,11,12,13,14]];
const TRIPLE_PAIR_SEQS = [[1,2,3],[2,3,4],[3,4,5],[4,5,6],[5,6,7],[6,7,8],[7,8,9],
  [8,9,10],[9,10,11],[10,11,12],[11,12,13],[12,13,14]];
const STEEL_SEQS = [[1,2],[2,3],[3,4],[4,5],[5,6],[6,7],[7,8],[8,9],
  [9,10],[10,11],[11,12],[12,13],[13,14]];

const rankOf = id => { const low = id & 1023; return low === SJ ? 15 : low === BJ ? 16 : id & 127; };
const isJoker = id => (id & 1023) >= SJ;
const suitOf = id => (isJoker(id) ? -1 : (id >> 7) & 3);
const isHeartLevel = (id, lv) => !isJoker(id) && suitOf(id) === 1 && rankOf(id) === lv;
const powerOf = (r, lv) => (r === 16 ? POWER_BIG : r === 15 ? POWER_SMALL : r === lv ? POWER_LEVEL : r);
const seqRank = v => (v === 1 ? 14 : v);
const makeCard = (s, r, copy = 0) => (copy << 10) | (s << 7) | r;
const atlasIndex = id => (rankOf(id) === 15 ? 52 : rankOf(id) === 16 ? 53 : (rankOf(id) - 2) * 4 + suitOf(id));
const isBomb = t => t === T.BOMB || t === T.FLUSH_STRAIGHT || t === T.JOKER_BOMB;
const cmpCard = (a,b) => rankOf(a) !== rankOf(b) ? rankOf(a) - rankOf(b) : a - b;
const typeName = t => TYPE_NAMES[t] || '无';

function describe(p) {
  if (!p) return '不出';
  const r = p.main_rank, t = p.type;
  if (t === T.SINGLE) {
    if (r === 15) return '小王';
    if (r === 16) return '大王';
    return RANK_CHARS[r] + ' 单张';
  }
  if (t === T.STRAIGHT || t === T.FLUSH_STRAIGHT || t === T.STEEL_PLATE || t === T.DOUBLE_TRIPLE)
    return `${typeName(t)} · ${RANK_CHARS[Math.max(2, Math.min(14, r))]}`;
  if (t === T.BOMB) return `${p.length}张炸弹 · ${RANK_CHARS[Math.max(2, Math.min(14, r))]}`;
  return `${typeName(t)} · ${RANK_CHARS[Math.max(2, Math.min(14, r))]}`;
}

function buildDeck() {
  const d = [];
  for (let copy = 0; copy < 2; copy++) {
    for (let s = 0; s < 4; s++)
      for (let r = 2; r <= 14; r++) d.push(makeCard(s, r, copy));
    d.push((copy << 10) | SJ, (copy << 10) | BJ);
  }
  return d;
}

function dealHands(seed) {
  const d = buildDeck();
  let s = seed >>> 0 || (Math.random() * 0xffffffff) >>> 0;
  const rand = () => { s = (Math.imul(1664525, s) + 1013904223) >>> 0; return s / 4294967296; };
  for (let i = d.length - 1; i > 0; i--) {
    const j = Math.floor(rand() * (i + 1));
    [d[i], d[j]] = [d[j], d[i]];
  }
  const hands = [[],[],[],[]];
  d.forEach((c, i) => hands[i % 4].push(c));
  hands.forEach(h => h.sort(cmpCard));
  // 翻出一张牌，抓到者先出
  const starter = Math.floor(rand() * 4);
  const flip_card = hands[starter][Math.floor(rand() * hands[starter].length)];
  return { hands, starter, flip_card };
}

function getPower(p) {
  const rp = p.main_power !== undefined ? p.main_power : powerOf(p.main_rank, 2);
  if (p.type === T.JOKER_BOMB) return [3,4,POWER_BIG];
  if (p.type === T.BOMB) return p.length >= 6 ? [2,p.length,rp] : [1,p.length,0,rp];
  if (p.type === T.FLUSH_STRAIGHT) return [1,5,1,rp];
  return [0,rp];
}
function cmpPower(a,b) {
  for (let i = 0; i < Math.min(a.length,b.length); i++)
    if (a[i] !== b[i]) return a[i] > b[i] ? 1 : -1;
  return 0;
}
function beats(a, b) {
  if (!a || a.type === T.NONE) return false;
  if (!b || b.type === T.NONE) return true;
  if (isBomb(a.type) && !isBomb(b.type)) return true;
  if (!isBomb(a.type) && isBomb(b.type)) return false;
  if (isBomb(a.type)) return cmpPower(getPower(a), getPower(b)) > 0;
  return a.type === b.type && a.length === b.length && (a.main_power ?? 0) > (b.main_power ?? 0);
}

function analyze(cards, lv = 2) {
  if (!cards || cards.length === 0) return [];
  const wanted = [...cards].sort(cmpCard);
  const byRank = {};
  for (const c of wanted) {
    const r = rankOf(c);
    (byRank[r] ||= []).push(c);
  }
  const results = [], seen = new Set();
  const add = (type, main_rank, length, picked, suit = -1) => {
    if (picked.length !== wanted.length) return;
    const ps = [...picked].sort(cmpCard);
    if (ps.some((v,i) => v !== wanted[i])) return;
    const key = `${type}_${main_rank}_${length}_${suit}`;
    if (seen.has(key)) return;
    seen.add(key);
    results.push({ type, main_rank, main_power: powerOf(main_rank, lv),
                   length: ps.length, cards: ps, suit });
  };

  for (const c of wanted) add(T.SINGLE, rankOf(c), 1, [c], suitOf(c));

  for (let r = 2; r <= 14; r++) {
    const pool = byRank[r] || [], cnt = pool.length;
    if (cnt === 2) add(T.PAIR, r, 2, pool);
    else if (cnt === 3) add(T.TRIPLE, r, 3, pool);
    else if (cnt >= 4 && cnt <= 10) add(T.BOMB, r, cnt, pool);
  }

  for (let tr = 2; tr <= 14; tr++) {
    const tp = byRank[tr] || [];
    if (tp.length !== 3) continue;
    for (let pr = 2; pr <= 14; pr++) {
      if (pr === tr) continue;
      const pp = byRank[pr] || [];
      if (pp.length !== 2) continue;
      add(T.FULL_HOUSE, tr, 5, [...tp, ...pp]);
    }
  }

  for (const seq of TRIPLE_PAIR_SEQS) {
    const pick = []; let ok = true;
    for (const v of seq) {
      const p = byRank[seqRank(v)] || [];
      if (p.length !== 2) { ok = false; break; }
      pick.push(...p);
    }
    if (ok) add(T.DOUBLE_TRIPLE, seq[seq.length-1], 6, pick);
  }

  for (const seq of STRAIGHT_SEQS) {
    const pick = []; let ok = true;
    for (const v of seq) {
      const p = byRank[seqRank(v)] || [];
      if (!p.length) { ok = false; break; }
      pick.push(p[0]);
    }
    if (ok) add(T.STRAIGHT, seq[seq.length-1], 5, pick);
  }

  for (let s = 0; s < 4; s++) for (const seq of STRAIGHT_SEQS) {
    const pick = []; let ok = true;
    for (const v of seq) {
      const p = (byRank[seqRank(v)] || []).find(c => suitOf(c) === s);
      if (p === undefined) { ok = false; break; }
      pick.push(p);
    }
    if (ok) add(T.FLUSH_STRAIGHT, seq[seq.length-1], 5, pick, s);
  }

  for (const seq of STEEL_SEQS) {
    const pick = []; let ok = true;
    for (const v of seq) {
      const p = byRank[seqRank(v)] || [];
      if (p.length !== 3) { ok = false; break; }
      pick.push(...p);
    }
    if (ok) add(T.STEEL_PLATE, seq[seq.length-1], 6, pick);
  }

  const sj = byRank[15] || [], bj = byRank[16] || [];
  if (sj.length === 2 && bj.length === 2) add(T.JOKER_BOMB, 16, 4, [sj[0], sj[1], bj[0], bj[1]]);
  return results;
}

function validatePlay(cards, last, lv = 2) {
  let best = null, bestPower = null;
  for (const p of analyze(cards, lv)) {
    if (beats(p, last)) {
      const pw = getPower(p);
      if (!best || cmpPower(pw, bestPower) > 0) { best = p; bestPower = pw; }
    }
  }
  return best;
}

/* ---------------- AI ---------------- */
function buildCandidates(hand, lv, wantType = T.NONE, wantLen = -1) {
  const byRank = {};
  for (const c of hand) (byRank[rankOf(c)] ||= []).push(c);
  const out = [], seen = new Set();
  const add = cs => {
    const s = [...cs].sort((a,b) => a-b), k = s.join(',');
    if (!seen.has(k)) { seen.add(k); out.push(s); }
  };
  const pass = (t, len) => {
    if (wantType === T.NONE) return true;
    if (t === T.BOMB && wantType === T.BOMB) return true;
    return wantType === t && (wantLen < 0 || wantLen === len);
  };

  if (pass(T.SINGLE, 1)) {
    for (let r = 2; r <= 16; r++) {
      const p = byRank[r];
      if (p && p.length) add([p[0]]);
    }
  }
  for (let r = 2; r <= 14; r++) {
    const pool = byRank[r] || [], cnt = pool.length;
    if (cnt >= 2 && pass(T.PAIR, 2)) add(pool.slice(0,2));
    if (cnt >= 3 && pass(T.TRIPLE, 3)) add(pool.slice(0,3));
    if (cnt >= 4) for (let n = 4; n <= cnt; n++)
      if (pass(T.BOMB, n)) add(pool.slice(0,n));
  }
  if (pass(T.FULL_HOUSE, 5)) for (let tr = 2; tr <= 14; tr++) {
    const tp = byRank[tr] || [];
    if (tp.length < 3) continue;
    for (let pr = 2; pr <= 14; pr++) {
      if (pr === tr) continue;
      const pp = byRank[pr] || [];
      if (pp.length < 2) continue;
      add([...tp.slice(0,3), ...pp.slice(0,2)]);
    }
  }
  if (pass(T.DOUBLE_TRIPLE, 6)) for (const seq of TRIPLE_PAIR_SEQS) {
    const pick = []; let ok = true;
    for (const v of seq) {
      const p = byRank[seqRank(v)] || [];
      if (p.length < 2) { ok = false; break; }
      pick.push(p[0], p[1]);
    }
    if (ok) add(pick);
  }
  if (pass(T.STRAIGHT, 5)) for (const seq of STRAIGHT_SEQS) {
    const pick = []; let ok = true;
    for (const v of seq) {
      const p = byRank[seqRank(v)] || [];
      if (!p.length) { ok = false; break; }
      pick.push(p[0]);
    }
    if (ok) add(pick);
  }
  if (pass(T.FLUSH_STRAIGHT, 5)) for (let s = 0; s < 4; s++) for (const seq of STRAIGHT_SEQS) {
    const pick = []; let ok = true;
    for (const v of seq) {
      const p = (byRank[seqRank(v)] || []).find(c => suitOf(c) === s);
      if (p === undefined) { ok = false; break; }
      pick.push(p);
    }
    if (ok) add(pick);
  }
  if (pass(T.STEEL_PLATE, 6)) for (const seq of STEEL_SEQS) {
    const pick = []; let ok = true;
    for (const v of seq) {
      const p = byRank[seqRank(v)] || [];
      if (p.length < 3) { ok = false; break; }
      pick.push(p[0], p[1], p[2]);
    }
    if (ok) add(pick);
  }
  if (wantType === T.NONE || wantType === T.JOKER_BOMB) {
    const sj = byRank[15] || [], bj = byRank[16] || [];
    if (sj.length === 2 && bj.length === 2) add([sj[0], sj[1], bj[0], bj[1]]);
  }
  return out;
}

function aiDecide(hand, last, ctx) {
  const lv = ctx.level || 2, seat = ctx.seat ?? -1, style = ctx.style || 'steady';
  const counts = ctx.counts || [27,27,27,27];
  const finished = ctx.finished || [false,false,false,false];
  const lastOwner = ctx.last_owner ?? -1;
  const teammateLead = lastOwner >= 0 && ((seat % 2) === (lastOwner % 2));
  let oppMin = 99;
  for (let i = 0; i < 4; i++)
    if (seat >= 0 && (i % 2) !== (seat % 2) && !finished[i]) oppMin = Math.min(oppMin, counts[i]);

  const cands = buildCandidates(hand, lv, last ? last.type : T.NONE, last ? last.length : -1);
  let best = null, bestScore = 1e9;
  for (const cand of cands) {
    const interp = validatePlay(cand, last, lv);
    if (!interp) continue;
    const s = aiScore(cand, interp, hand, lv, last, teammateLead, oppMin, style);
    if (s < bestScore) { bestScore = s; best = { cards: cand, interp }; }
  }
  if (!best) return { cards: [], interp: null };
  if (teammateLead && last && best.cards.length !== hand.length) return { cards: [], interp: null };
  return best;
}

function aiScore(cand, interp, hand, lv, last, teammateLead, oppMin, style) {
  const t = interp.type, n = cand.length, bomb = isBomb(t);
  if (n === hand.length) return -1000;
  let score = -n * 7;
  const used = {}, hold = {};
  for (const c of cand) used[rankOf(c)] = (used[rankOf(c)]||0)+1;
  for (const c of hand) hold[rankOf(c)] = (hold[rankOf(c)]||0)+1;
  for (const r of Object.keys(used))
    if (hold[r] > used[r] && used[r] >= 2 && !bomb) score += 12 * used[r];
  for (const c of cand) {
    const r = rankOf(c);
    if (r === 16) score += 26;
    else if (r === 15) score += 20;
    else if (r === lv) score += 5;
    else if (r === 14) score += 6;
  }
  if (bomb) {
    let cost = t === T.JOKER_BOMB ? 260 : (t === T.FLUSH_STRAIGHT ? 120 : (95 + 35 * Math.max(0, n - 4)));
    if (oppMin <= 2) cost *= 0.25;
    else if (oppMin <= 5) cost *= 0.55;
    if (style === 'bomber') cost *= 0.55;
    else if (style === 'aggressive') cost *= 0.8;
    else cost *= 1.15;
    score += cost;
  } else if (!last) {
    if (t === T.SINGLE) score += 18;
    else if (t === T.PAIR) score += 8;
    else if (t === T.TRIPLE || t === T.FULL_HOUSE) score -= 4;
    else score -= 14;
  }
  if (teammateLead) score += 200;
  if (oppMin <= 3 && last) score -= 30;
  if (style === 'aggressive') score -= 6;
  else if (style === 'bomber') score -= 10;
  return score + (Math.random() * 5 - 2.5);
}

if (typeof module !== 'undefined') module.exports = { T, SJ, BJ, rankOf, suitOf, isHeartLevel, powerOf,
  makeCard, atlasIndex, analyze, beats, validatePlay, dealHands, aiDecide, describe, TYPE_NAMES,
  STRAIGHT_SEQS, TRIPLE_PAIR_SEQS, STEEL_SEQS };
