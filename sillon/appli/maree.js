// La marée : une lumière qui avance de gauche à droite avec le morceau, et dont la hauteur est le volume.
// Ses couleurs viennent de la pochette. Rien du son n'est analysé, seul le niveau de sortie de Windows la fait onduler.
export const okl = (L, C, h) => {
  h *= Math.PI / 180; const a = C * Math.cos(h), b = C * Math.sin(h);
  const l = (L + .3963377774 * a + .2158037573 * b) ** 3, m = (L - .1055613458 * a - .0638541728 * b) ** 3, s = (L - .0894841775 * a - 1.291485548 * b) ** 3;
  return [4.0767416621 * l - 3.3077115913 * m + .2309699292 * s, -1.2684380046 * l + 2.6097574011 * m - .3413193965 * s, -.0041960863 * l - .7034186147 * m + 1.707614701 * s].map(v => Math.max(0, v));
};

const VERT = 'attribute vec2 a;void main(){gl_Position=vec4(a,0.,1.);}';
// Le hasard vient d'une image G tirée d'avance (chaque point y range aussi ses trois voisins) : le calculer avec sin()
// donne des blocs aux bords nets sur certaines cartes graphiques, qui n'arrondissent pas pareil d'un point à l'autre.
// p : avancement, v : hauteur, n : niveau sonore, t : temps, A B C : lumières, D : nuit, s : paroles affichées (la lumière s'approfondit derrière elles)
const FRAG = `precision highp float;
uniform vec2 T;uniform float p,v,n,t,s;uniform vec3 A,B,C,D;uniform sampler2D G;
float h(vec2 q){return fract(sin(dot(q,vec2(127.1,311.7)))*43758.5453);}
float b(vec2 q){vec2 i=floor(q),f=q-i;f=f*f*(3.-2.*f);vec4 g=texture2D(G,(i+.5)/256.);return mix(mix(g.r,g.g,f.x),mix(g.b,g.a,f.x),f.y);}
float F(vec2 q){return b(q)*.6+b(q*2.1+7.)*.28+b(q*4.3+3.)*.12;}
void main(){
 vec2 u=gl_FragCoord.xy/T;vec2 q=vec2(u.x*T.x/T.y,u.y);float calme=smoothstep(.02,.3,v);
 float ht=v+(.014*sin(q.x*5.+t*.9)+.010*sin(q.x*11.-t*1.4)+n*.028*sin(q.x*15.-t*5.)*exp(-abs(u.x-p)*7.))*mix(.35,1.,calme);
 float dx=smoothstep(-1.5,1.5,(p-u.x)*T.x),dy=smoothstep(-1.,1.,(ht-u.y)*T.y);
 vec3 fo=D*(.75+.35*u.y);
 fo+=A*.20*exp(-max(0.,u.x-p)*5.)*smoothstep(ht+.3,ht-.1,u.y)*mix(.5,1.,calme);
 fo+=A*.16*exp(-max(0.,u.y-ht)*5.)*smoothstep(-.16,.1,p-u.x)*mix(.4,1.,calme);
 fo+=D*.55*dy*(1.-dx);
 vec3 c=fo;
 if(dx*dy>0.){
  vec2 w=vec2(F(q*1.3+vec2(t*.10,t*.05)),F(q*1.3+vec2(4.-t*.07,t*.09)));
  float k=F(q*vec2(1.1,1.7)+w*2.6+vec2(-t*.12,0.));
  float pli=pow(max(0.,1.-abs(2.*F(q*vec2(.9,2.)+w*3.1-vec2(t*.09,0.))-1.)),5.);
  vec3 L=mix(A,B,smoothstep(.25,.75,k))*(.50+.62*w.x);
  L+=C*pli*(.30+n*.35);L+=C*.30*exp(-max(0.,p-u.x)*(16.-n*7.));
  L*=.62+.5*smoothstep(0.,max(ht,.05),u.y);
  c=mix(fo,L,dx*dy);
 }
 float so=s*smoothstep(.36,.66,u.x)*smoothstep(-.02,.42,u.y);
 c+=C*exp(-abs(u.y-ht)*T.y/9.)*.45*dx*(1.-so*.6);
 c*=1.-so*.77;
 c=pow(c,vec3(1./2.2));c+=(h(gl_FragCoord.xy)-.5)/200.;gl_FragColor=vec4(c,1.);
}`;

export function maree(cv) {
  const gl = cv.getContext('webgl', { antialias: false, alpha: false, powerPreference: 'low-power' }); if (!gl) return null;
  const piece = (type, s) => { const x = gl.createShader(type); gl.shaderSource(x, s); gl.compileShader(x); if (!gl.getShaderParameter(x, gl.COMPILE_STATUS)) throw Error(gl.getShaderInfoLog(x)); return x; };
  const P = gl.createProgram(); gl.attachShader(P, piece(gl.VERTEX_SHADER, VERT)); gl.attachShader(P, piece(gl.FRAGMENT_SHADER, FRAG)); gl.linkProgram(P);
  if (!gl.getProgramParameter(P, gl.LINK_STATUS)) throw Error(gl.getProgramInfoLog(P)); gl.useProgram(P);
  gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer()); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
  const a = gl.getAttribLocation(P, 'a'); gl.enableVertexAttribArray(a); gl.vertexAttribPointer(a, 2, gl.FLOAT, false, 0, 0);
  const N = 256, r = new Uint8Array(N * N), g = new Uint8Array(N * N * 4); let x = 2463534242; for (let i = 0; i < r.length; i++) { x ^= x << 13; x ^= x >>> 17; x ^= x << 5; r[i] = x >>> 24; }
  for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) { const d = (i + 1) % N, e = (j + 1) % N; g.set([r[j * N + i], r[j * N + d], r[e * N + i], r[e * N + d]], (j * N + i) * 4); }
  gl.bindTexture(gl.TEXTURE_2D, gl.createTexture()); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, N, N, 0, gl.RGBA, gl.UNSIGNED_BYTE, g);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST); // hors de l'image, elle se répète
  let nb = 0, vu = 0; const un = new Uint8Array(4), u = Object.fromEntries(['T', 'p', 'v', 'n', 't', 's', 'A', 'B', 'C', 'D'].map(k => [k, gl.getUniformLocation(P, k)]));
  // Rend « false » si la carte graphique ne dessine plus : certaines s'arrêtent sans le dire et laissent un écran noir. Un point dessiné est toujours opaque.
  return (o, ech) => {
    const w = Math.max(1, Math.round(cv.clientWidth * ech)), h = Math.max(1, Math.round(cv.clientHeight * ech));
    if (cv.width !== w || cv.height !== h) { cv.width = w; cv.height = h; gl.viewport(0, 0, w, h); }
    gl.uniform2f(u.T, w, h); for (const k in o) typeof o[k] === 'number' ? gl.uniform1f(u[k], o[k]) : gl.uniform3fv(u[k], o[k]);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    const t = Date.now(); if (nb++ > 5 && t - vu < 1500) return true; vu = t;
    gl.readPixels(w >> 1, h >> 1, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, un); return un[3] > 0;
  };
}
// Dessine, et rallume la lumière sur une surface neuve si elle s'éteint. Après trois pannes en une minute, « panne » pose un fond simple.
export function lumiere(id, panne) {
  let M = null, pannes = [];
  const allumer = () => {
    const cv = document.getElementById(id); try { M = maree(cv); } catch (e) { M = null; console.warn('lumière indisponible', e.message); }
    cv.addEventListener('webglcontextlost', () => { if (cv.isConnected) rallumer(); }); if (!M) panne();
  };
  const rallumer = () => {
    const t = Date.now(); pannes = pannes.filter(x => t - x < 60000); pannes.push(t); console.warn('lumière éteinte, panne ' + pannes.length); M = null; if (pannes.length > 3) { panne(); return; }
    const cv = document.getElementById(id); cv.replaceWith(cv.cloneNode()); allumer();
  };
  allumer(); return { get va() { return !!M; }, peindre(o, ech) { if (M && !M(o, ech)) { rallumer(); if (M) M(o, ech); } } };
}
