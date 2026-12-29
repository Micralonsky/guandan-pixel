/* 像素绘制工具 + Balatro 风格特效系统 */
const COL = {
  ink:'#12132B', ink2:'#222342', panel:'#353562', panelHi:'#4E508A',
  cream:'#F8F3E0', shadow:'#9692B0', red:'#E84855', black:'#24243A',
  gold:'#FFD166', goldDk:'#D49230', cyan:'#4ECDC4', purple:'#A06CD5',
  green:'#6BCB77', orange:'#FF9F45', pink:'#FF8AB2', white:'#FFFFFF'
};

const FONT5X7 = {
 A:['01110','10001','10001','11111','10001','10001','10001'],
 B:['11110','10001','10001','11110','10001','10001','11110'],
 C:['01111','10000','10000','10000','10000','10000','01111'],
 D:['11110','10001','10001','10001','10001','10001','11110'],
 E:['11111','10000','10000','11110','10000','10000','11111'],
 F:['11111','10000','10000','11110','10000','10000','10000'],
 G:['01111','10000','10000','10111','10001','10001','01110'],
 H:['10001','10001','10001','11111','10001','10001','10001'],
 I:['11111','00100','00100','00100','00100','00100','11111'],
 J:['00111','00010','00010','00010','10010','10010','01100'],
 K:['10001','10010','10100','11000','10100','10010','10001'],
 L:['10000','10000','10000','10000','10000','10000','11111'],
 M:['10001','11011','10101','10101','10001','10001','10001'],
 N:['10001','11001','10101','10011','10001','10001','10001'],
 O:['01110','10001','10001','10001','10001','10001','01110'],
 P:['11110','10001','10001','11110','10000','10000','10000'],
 Q:['01110','10001','10001','10001','10101','10010','01101'],
 R:['11110','10001','10001','11110','10100','10010','10001'],
 S:['01111','10000','10000','01110','00001','00001','11110'],
 T:['11111','00100','00100','00100','00100','00100','00100'],
 U:['10001','10001','10001','10001','10001','10001','01110'],
 V:['10001','10001','10001','10001','10001','01010','00100'],
 W:['10001','10001','10001','10101','10101','11011','10001'],
 X:['10001','10001','01010','00100','01010','10001','10001'],
 Y:['10001','10001','01010','00100','00100','00100','00100'],
 Z:['11111','00001','00010','00100','01000','10000','11111'],
 '0':['01110','10011','10101','10101','11001','10001','01110'],
 '1':['00100','01100','00100','00100','00100','00100','01110'],
 '2':['01110','10001','00001','00010','00100','01000','11111'],
 '3':['11110','00001','00001','01110','00001','00001','11110'],
 '4':['00010','00110','01010','10010','11111','00010','00010'],
 '5':['11111','10000','11110','00001','00001','10001','01110'],
 '6':['01110','10000','10000','11110','10001','10001','01110'],
 '7':['11111','00001','00010','00100','01000','01000','01000'],
 '8':['01110','10001','10001','01110','10001','10001','01110'],
 '9':['01110','10001','10001','01111','00001','00001','01110'],
 '!':['00100','00100','00100','00100','00100','00000','00100'],
 '+':['00000','00100','00100','11111','00100','00100','00000'],
 '-':['00000','00000','00000','11111','00000','00000','00000'],
 ':':['00000','00100','00100','00000','00100','00100','00000'],
 ' ':['00000','00000','00000','00000','00000','00000','00000']
};

function pixelText(ctx, text, x, y, scale = 2, color = COL.gold, shadow = true) {
  const up = String(text).toUpperCase();
  const draw = (ox, oy, c) => {
    ctx.fillStyle = c;
    let cx = Math.floor(x + ox), cy = Math.floor(y + oy);
    for (const ch of up) {
      const rows = FONT5X7[ch] || FONT5X7[' '];
      for (let r = 0; r < rows.length; r++)
        for (let c2 = 0; c2 < rows[r].length; c2++)
          if (rows[r][c2] === '1') ctx.fillRect(cx + c2*scale, cy + r*scale, scale, scale);
      cx += 6*scale;
    }
  };
  if (shadow) draw(scale, scale, 'rgba(12,12,28,0.85)');
  draw(0, 0, color);
}

function text(ctx, str, x, y, size = 14, color = COL.cream, align = 'left', bold = true) {
  ctx.save();
  ctx.font = `${bold ? 'bold ' : ''}${size}px "Microsoft YaHei","PingFang SC",monospace`;
  ctx.textAlign = align;
  ctx.textBaseline = 'middle';
  ctx.fillStyle = 'rgba(10,10,24,0.9)';
  ctx.fillText(str, Math.floor(x)+1, Math.floor(y)+1);
  ctx.fillStyle = color;
  ctx.fillText(str, Math.floor(x), Math.floor(y));
  ctx.restore();
}

function panel(ctx, x, y, w, h, border = COL.panelHi, fill = 'rgba(20,20,46,0.96)', nails = false) {
  ctx.fillStyle = fill;
  ctx.fillRect(x, y, w, h);
  ctx.fillStyle = border;
  ctx.fillRect(x, y, w, 2); ctx.fillRect(x, y+h-2, w, 2);
  ctx.fillRect(x, y, 2, h); ctx.fillRect(x+w-2, y, 2, h);
  ctx.fillStyle = 'rgba(255,255,255,0.08)';
  ctx.fillRect(x+3, y+3, w-6, 2);
  if (nails) {
    ctx.fillStyle = COL.gold;
    [[x+3,y+3],[x+w-6,y+3],[x+3,y+h-6],[x+w-6,y+h-6]].forEach(([nx,ny]) => ctx.fillRect(nx,ny,3,3));
  }
}

function drawCard(ctx, img, id, x, y, w = 80, h = 112, selected = false, faceDown = false) {
  if (!img) return;
  const idx = faceDown ? 54 : atlasIndex(id);
  const sx = (idx & 7) * 80, sy = (idx >> 3) * 112;
  const lift = selected ? 18 : 0;
  const dy = y - lift;
  ctx.fillStyle = 'rgba(8,8,20,0.75)';
  ctx.fillRect(Math.floor(x+3), Math.floor(dy+4), w, h);
  if (selected) {
    ctx.fillStyle = COL.gold;
    ctx.fillRect(Math.floor(x-4), Math.floor(dy-4), w+8, h+8);
    ctx.fillStyle = COL.orange;
    ctx.fillRect(Math.floor(x-2), Math.floor(dy-2), w+4, h+4);
  }
  ctx.imageSmoothingEnabled = false;
  ctx.drawImage(img, sx, sy, 80, 112, Math.floor(x), Math.floor(dy), w, h);
}

function drawAvatar(ctx, img, idx, x, y, size = 64, custom = null) {
  ctx.fillStyle = COL.gold;
  ctx.fillRect(x-2, y-2, size+4, size+4);
  ctx.imageSmoothingEnabled = false;
  if (custom && custom.complete && custom.naturalWidth) {
    ctx.drawImage(custom, 0, 0, custom.naturalWidth, custom.naturalHeight,
      Math.floor(x), Math.floor(y), size, size);
  } else if (img) {
    ctx.drawImage(img, clampi(idx,0,5)*32, 0, 32, 32, Math.floor(x), Math.floor(y), size, size);
  }
}
function clampi(v, a, b) { return Math.max(a, Math.min(b, Math.floor(v))); }

/* 完牌「喝茶」徽章：像素茶杯 + 喝茶字样，叠在头像上 */
function drawTeaBadge(ctx, x, y, w = 52, h = 18) {
  ctx.fillStyle = 'rgba(28,18,36,0.96)';
  ctx.fillRect(x, y, w, h);
  ctx.fillStyle = COL.gold;
  ctx.fillRect(x, y, w, 2); ctx.fillRect(x, y + h - 2, w, 2);
  ctx.fillRect(x, y, 2, h); ctx.fillRect(x + w - 2, y, 2, h);
  const cup = ['10000001','11111111','10111101','10111101','10111101','01111110','00111100','01111110'];
  const bx = x + 4, by = y + 5;
  ctx.fillStyle = COL.cream;
  for (let r = 0; r < cup.length; r++)
    for (let c = 0; c < cup[r].length; c++)
      if (cup[r][c] === '1') ctx.fillRect(bx + c, by + r, 1, 1);
  text(ctx, '喝茶', x + 15, y + h / 2, 11, COL.gold, 'left');
}

/* 本地头像像素化：居中正方形裁切 → 32×32 → 限色 32 色像素调色板 */
const AVATAR_PALETTE = [
  '#12132B','#24243A','#353562','#4E508A','#9692B0','#F8F3E0','#FFFFFF',
  '#FFD166','#D49230','#FF9F45','#E84855','#FF8AB2','#A06CD5','#4ECDC4','#6BCB77',
  '#2B1B36','#4A2C3A','#6E4238','#96604A','#C98C6A','#E8B892','#F6D4B0','#8B5A3C',
  '#5C3A28','#38302E','#1F2A44','#2E5266','#3A7D7B','#8A3C5C','#C45A76','#D8C2A0','#7C8FA8'
];
function pixelizeAvatar(img, onDone) {
  const c = document.createElement('canvas');
  c.width = 32; c.height = 32;
  const g = c.getContext('2d');
  g.imageSmoothingEnabled = false;
  const w = img.naturalWidth || img.width, h = img.naturalHeight || img.height;
  const side = Math.min(w, h);
  g.drawImage(img, (w - side) / 2, (h - side) / 2, side, side, 0, 0, 32, 32);
  const frame = g.getImageData(0, 0, 32, 32);
  const pal = AVATAR_PALETTE.map(hex => [
    parseInt(hex.slice(1,3),16), parseInt(hex.slice(3,5),16), parseInt(hex.slice(5,7),16)
  ]);
  const d = frame.data;
  for (let i = 0; i < d.length; i += 4) {
    const r = d[i], gg = d[i+1], b = d[i+2];
    let best = pal[0], bestDist = 1e9;
    for (const p of pal) {
      const dist = (r-p[0])**2 * 0.30 + (gg-p[1])**2 * 0.59 + (b-p[2])**2 * 0.11;
      if (dist < bestDist) { bestDist = dist; best = p; }
    }
    d[i] = best[0]; d[i+1] = best[1]; d[i+2] = best[2];
  }
  g.putImageData(frame, 0, 0);
  const url = c.toDataURL('image/png');
  const out = new Image();
  out.onload = () => onDone(url, out);
  out.src = url;
}

class FX {
  constructor() {
    this.particles = []; this.waves = []; this.popups = [];
    this.flash = 0; this.shake = 0; this.combo = 1; this.comboTimer = 0;
  }
  burst(x, y, color, count = 14, speed = 130) {
    for (let i = 0; i < count; i++) {
      const a = Math.random()*Math.PI*2, s = speed*(0.35+Math.random()*0.9), life = 0.35+Math.random()*0.4;
      this.particles.push({ x:x+(Math.random()*16-8), y:y+(Math.random()*16-8),
        vx:Math.cos(a)*s, vy:Math.sin(a)*s-40, life, max:life, color, size:2+Math.floor(Math.random()*4) });
    }
  }
  popup(x, y, txt, color = COL.gold, scale = 3) {
    this.popups.push({ x, y, txt, color, scale, life: 1.15, max: 1.15 });
  }
  effect(kind, x, y) {
    switch (kind) {
      case 'select': this.burst(x,y,COL.gold,5,70); sfx.play('select'); break;
      case 'play': this.burst(x,y,COL.cyan,14,120); this.combo=Math.min(12,this.combo+1); this.comboTimer=2.8;
        sfx.play('combo',{level:this.combo}); sfx.play('play'); break;
      case 'pass': sfx.play('pass'); break;
      case 'bomb':
        this.burst(x,y,COL.orange,60,290); this.burst(x,y,COL.gold,32,190);
        this.waves.push({x,y,r:12,speed:620,life:0.45,max:0.45,color:COL.gold});
        this.flash=0.7; this.shake=12; this.combo=Math.min(12,this.combo+3); this.comboTimer=2.8;
        this.popup(x-60,y-48,'BOMB!',COL.gold,4); sfx.play('bomb'); break;
      case 'flush':
        this.burst(x,y,COL.cyan,44,230);
        this.waves.push({x,y,r:10,speed:480,life:0.4,max:0.4,color:COL.cyan});
        this.shake=7; this.popup(x-52,y-44,'FLUSH!',COL.cyan,3); sfx.play('flush'); break;
      case 'joker':
        this.burst(x,y,COL.purple,80,320); this.burst(x,y,COL.gold,48,240);
        this.flash=0.9; this.shake=18; this.combo=Math.min(12,this.combo+5); this.comboTimer=3;
        this.popup(x-60,y-52,'JOKER!',COL.gold,4); sfx.play('joker'); break;
      case 'levelup':
        this.burst(480,220,COL.gold,50,230); this.popup(380,190,'LEVEL UP!',COL.gold,4); sfx.play('levelup'); break;
      case 'win':
        this.burst(480,220,COL.gold,90,280); this.popup(360,190,'WIN!',COL.cyan,5); sfx.play('win'); break;
    }
  }
  update(dt) {
    for (let i=this.particles.length-1;i>=0;i--) {
      const p=this.particles[i]; p.life-=dt;
      if (p.life<=0){this.particles.splice(i,1);continue;}
      p.x+=p.vx*dt; p.y+=p.vy*dt; p.vy+=260*dt; p.vx*=0.985;
    }
    for (let i=this.waves.length-1;i>=0;i--) {
      const w=this.waves[i]; w.life-=dt;
      if (w.life<=0){this.waves.splice(i,1);continue;}
      w.r+=w.speed*dt;
    }
    for (let i=this.popups.length-1;i>=0;i--) {
      const q=this.popups[i]; q.life-=dt;
      if (q.life<=0){this.popups.splice(i,1);continue;}
      q.y-=32*dt;
    }
    this.flash=Math.max(0,this.flash-dt*2.6);
    this.shake=Math.max(0,this.shake-dt*38);
    if (this.comboTimer>0){this.comboTimer-=dt;if(this.comboTimer<=0)this.combo=1;}
  }
  draw(ctx) {
    for (const w of this.waves) {
      ctx.globalAlpha=Math.max(0,w.life/w.max);
      ctx.fillStyle=w.color;
      for (let i=0;i<28;i++) {
        const a=Math.PI*2*i/28;
        ctx.fillRect(Math.floor(w.x+Math.cos(a)*w.r), Math.floor(w.y+Math.sin(a)*w.r), 6, 6);
      }
    }
    for (const p of this.particles) {
      ctx.globalAlpha=Math.max(0,p.life/p.max);
      ctx.fillStyle=p.color;
      ctx.fillRect(Math.floor(p.x),Math.floor(p.y),p.size,p.size);
    }
    ctx.globalAlpha=1;
    for (const q of this.popups) {
      ctx.save(); ctx.globalAlpha=Math.max(0,q.life/q.max);
      pixelText(ctx,q.txt,q.x,q.y,q.scale,q.color,true);
      ctx.restore();
    }
    if (this.combo>1 && this.comboTimer>0) {
      panel(ctx,760,24,176,44,COL.gold,'rgba(20,20,46,0.96)');
      pixelText(ctx,'MULT',774,39,2,COL.cyan);
      pixelText(ctx,'X'+this.combo,856,36,3,COL.gold);
    }
    if (this.flash>0.01) {
      ctx.fillStyle=`rgba(255,246,210,${Math.min(0.85,this.flash)})`;
      ctx.fillRect(0,0,960,540);
    }
  }
}
const fx = new FX();
