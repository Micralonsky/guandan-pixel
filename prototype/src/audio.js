/* Balatro 风格 Chiptune 音效 + 真实男女中文配音 */
class Chiptune {
  constructor() {
    this.ctx = null;
    this.sfxOn = true;
    this.bgmOn = false;
    this.voiceOn = true;
    this.bgmTimer = null;
    this.bgmStep = 0;
    this.lastBlip = 0;
  }
  ensure() {
    if (!this.ctx) {
      const AC = window.AudioContext || window.webkitAudioContext;
      this.ctx = new AC();
    }
    if (this.ctx.state === 'suspended') this.ctx.resume();
    return this.ctx;
  }
  tone(freq, dur, type = 'square', vol = 0.18, slideTo = null, delay = 0) {
    if (!this.sfxOn) return;
    const ctx = this.ensure();
    const t0 = ctx.currentTime + delay;
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();
    osc.type = type;
    osc.frequency.setValueAtTime(freq, t0);
    if (slideTo) osc.frequency.exponentialRampToValueAtTime(Math.max(20, slideTo), t0 + dur);
    gain.gain.setValueAtTime(vol, t0);
    gain.gain.exponentialRampToValueAtTime(0.001, t0 + dur);
    osc.connect(gain).connect(ctx.destination);
    osc.start(t0);
    osc.stop(t0 + dur + 0.01);
  }
  noise(dur, vol = 0.22, delay = 0) {
    if (!this.sfxOn) return;
    const ctx = this.ensure();
    const n = Math.floor(ctx.sampleRate * dur);
    const buf = ctx.createBuffer(1, n, ctx.sampleRate);
    const data = buf.getChannelData(0);
    for (let i = 0; i < n; i++) data[i] = (Math.random()*2-1) * (1 - i/n);
    const src = ctx.createBufferSource();
    const gain = ctx.createGain();
    gain.gain.value = vol;
    src.buffer = buf;
    src.connect(gain).connect(ctx.destination);
    src.start(ctx.currentTime + delay);
  }
  arp(freqs, dur, vol = 0.18, type = 'square') {
    freqs.forEach((f, i) => this.tone(f, dur, type, vol, null, i * dur));
  }
  play(name, params = {}) {
    if (!this.sfxOn) return;
    switch (name) {
      case 'hover': this.tone(1120, 0.025, 'square', 0.12); break;
      case 'select': this.tone(880, 0.045, 'square', 0.22); this.tone(1320, 0.035, 'square', 0.14, null, 0.04); break;
      case 'deal': this.noise(0.032, 0.16); this.tone(660, 0.025, 'square', 0.10); break;
      case 'play': this.tone(523.25, 0.055, 'square', 0.22); this.tone(783.99, 0.09, 'square', 0.20, null, 0.055); break;
      case 'pass': this.tone(420, 0.12, 'triangle', 0.22, 200); break;
      case 'bomb':
        this.tone(190, 0.42, 'square', 0.32, 42);
        this.noise(0.38, 0.28);
        this.arp([1046.5, 1318.5, 1567.98], 0.05, 0.16);
        break;
      case 'flush': this.arp([523.25,659.25,783.99,1046.5,1318.5], 0.055, 0.22); break;
      case 'joker': this.arp([523.25,659.25,783.99,1046.5,1318.5,1567.98,2093], 0.055, 0.24); break;
      case 'levelup': this.arp([392,523.25,659.25,783.99,1046.5], 0.07, 0.22); break;
      case 'win': this.arp([523.25,659.25,783.99,1046.5,783.99,1046.5,1318.5,1567.98], 0.085, 0.22); break;
      case 'lose': this.arp([392,349.23,311.13,261.63], 0.12, 0.20, 'triangle'); break;
      case 'tribute': this.arp([330,494], 0.08, 0.18); break;
      case 'combo': {
        const lv = Math.max(1, Math.min(12, params.level || 1));
        this.arp([440*Math.pow(1.05946, lv*2), 440*Math.pow(1.05946, (lv+4)*2)], 0.045, 0.18);
        break;
      }
      case 'voice_blip': {
        const base = params.gender === 'female' ? 320 : 195;
        this.arp([base, base*1.26, base*1.12], 0.055, 0.18, 'triangle');
        break;
      }
    }
  }
  toggleBgm() {
    this.bgmOn = !this.bgmOn;
    const bass = [110,0,110,0,146.83,0,130.81,0,98,0,98,0,130.81,0,164.81,0];
    const lead = [440,0,0,523.25,0,0,659.25,0,392,0,0,523.25,0,659.25,0,0];
    if (this.bgmTimer) { clearInterval(this.bgmTimer); this.bgmTimer = null; }
    if (this.bgmOn) {
      this.ensure();
      this.bgmTimer = setInterval(() => {
        if (!this.bgmOn) return;
        const i = this.bgmStep++ % 16;
        if (bass[i]) this.tone(bass[i], 0.16, 'square', 0.045);
        if (lead[i]) this.tone(lead[i], 0.16, 'triangle', 0.035);
      }, 170);
    }
    return this.bgmOn;
  }
  speak(voiceId, line, text, gender, onSubtitle) {
    if (text && onSubtitle) onSubtitle(text);
    if (!this.voiceOn) return;
    const key = voiceId + '_' + line;
    const uri = window.VOICE_B64 && window.VOICE_B64[key];
    if (uri) {
      try {
        const a = new Audio(uri);
        a.volume = 0.9;
        a.play().catch(() => this.play('voice_blip', { gender }));
        return;
      } catch (e) { /* fallthrough */ }
    }
    // 次级降级：浏览器中文语音合成（按性别挑声线）
    try {
      const vs = speechSynthesis.getVoices().filter(v => /zh|cmn/i.test(v.lang));
      if (vs.length && text) {
        const female = gender === 'female' || voiceId.startsWith('female');
        const v = vs.find(x => /xiaoxiao|huihui|tingting|mei|女|female/i.test(x.name)) ||
                  vs.find(x => /yunxi|yunjian|kangkang|男|male/i.test(x.name)) || vs[0];
        const u = new SpeechSynthesisUtterance(text);
        u.lang = v.lang; u.voice = v; u.rate = 1.08; u.pitch = female ? 1.22 : 0.85;
        speechSynthesis.cancel();
        speechSynthesis.speak(u);
        return;
      }
    } catch (e) {}
    this.play('voice_blip', { gender });
  }
}
const sfx = new Chiptune();
