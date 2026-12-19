precision highp float;
uniform sampler2D T,S;uniform vec2 ctr;uniform vec3 sun;uniform mat3 R;uniform float roll,rad,es;
float dec(float s){float a=(s*255.-128.)/127.;return sign(a)*a*a*.6;}
void main(){
vec2 q=(gl_FragCoord.xy-ctr)/rad;
float c=cos(roll),s=sin(roll);vec2 p=vec2(c*q.x-s*q.y,s*q.x+c*q.y);
float r=length(p);if(r>1.){gl_FragColor=vec4(0.);return;}
vec3 n=vec3(p,sqrt(max(0.,1.-r*r)));vec3 m=R*n;
float lon=atan(m.x,m.z),lat=asin(clamp(m.y,-1.,1.));
float u1=lon/6.2831853+.5,u2=atan(-m.x,-m.z)/6.2831853+1.,v=.5-lat/3.1415927;
vec3 a1=texture2D(T,vec2(u1,v)).rgb,a2=texture2D(T,vec2(u2,v)).rgb;
float e1=texture2D(S,vec2(u1,v*.5)).r,e2=texture2D(S,vec2(u2,v*.5)).r,n1=texture2D(S,vec2(u1,.5+v*.5)).r,n2=texture2D(S,vec2(u2,.5+v*.5)).r;
bool near=m.z>0.;vec3 al=near?a1:a2;float sE=dec(near?e1:e2),sN=dec(near?n1:n2);
vec3 E=normalize(vec3(cos(lon),0.,-sin(lon)));vec3 N=cross(m,E);
vec3 nb=normalize(m-1.5*(sE*E+sN*N));
float mu0=dot(nb,sun),mu=max(n.z,0.),g=dot(m,sun);
al=pow(al,vec3(1.9))*1.32;al=mix(vec3(dot(al,vec3(.3,.6,.1))),al,.8);
float li=0.;if(mu0>0.)li=min(1.35,.3*mu0+1.4*mu0/(mu0+mu+.001));
li*=smoothstep(-.05,.02,g);
vec3 col=al*li*1.05+vec3(.5,.62,.85)*al*es*max(m.z,0.);
col=pow(col,vec3(.92));
float aa=clamp((1.-r)*rad,0.,1.);
gl_FragColor=vec4(col*aa,aa);}
