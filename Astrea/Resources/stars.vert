attribute vec3 p;attribute vec2 m;
uniform mat3 C;uniform vec2 res,ctr;uniform float sc,proj,lim,dpr,tm,tw,gnd,earthR;uniform vec3 zen,earthD;
varying vec3 vc;varying float vi,vk,vs;
void main(){gl_PointSize=0.;gl_Position=vec4(2.,2.,2.,1.);vi=0.;vk=0.;vs=1.;vc=vec3(0.);
vec3 d=C*p;
if(proj<.5){if(d.z<.03)return;}else if(d.z<-.4)return;
if(earthR>0.&&dot(p,earthD)>cos(earthR))return;
vec2 s=proj<.5?d.xy/d.z*sc:d.xy*(2./(1.+d.z))*sc;
float mg=m.x;
if(gnd>.5){float al=dot(p,zen);mg+=al>0.?.18/(al+.05)-.17:1.05;}
float f=pow(10.,-.4*(mg-lim));if(f<.3)return;
float r=dpr*(.85+.5*log(1.+f));
vk=smoothstep(25.,900.,f);
float sz=max(3.*dpr,r*(2.6+5.*vk));
vs=r/(sz*.5);
vi=clamp(f*.42,0.,1.)*(.85+.15*vk);
float ph=fract(p.x*913.7+p.y*71.3+p.z*7.1);
if(tw>0.&&gnd>.5){float al=max(dot(p,zen),0.);vi*=1.-.3*(1.-al)*(.5+.5*sin(tm*(2.5+4.*ph)+ph*60.));}
float t=clamp((m.y+.35)/2.3,0.,1.);
vc=mix(mix(vec3(.66,.76,1.),vec3(1.,.98,.95),smoothstep(0.,.3,t)),vec3(1.,.74,.48),smoothstep(.3,1.,t));
gl_PointSize=sz;gl_Position=vec4((ctr+s)/res*2.-1.,0.,1.);}
