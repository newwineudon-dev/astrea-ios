precision highp float;
uniform sampler2D MW;uniform vec2 res,ctr,mC;uniform float sc,proj,mwA,sunA,space,gnd,pxa,earthR,gmst,mR,mG;
uniform mat3 Ci;uniform vec3 zc,hc,sunD,zen,nrt,earthD;
float hash(vec3 p){p=fract(p*.3183099+.1);p*=17.;return fract(p.x*p.y*p.z*(p.x+p.y+p.z));}
float noise(vec3 x){vec3 i=floor(x),f=fract(x);f=f*f*(3.-2.*f);
return mix(mix(mix(hash(i),hash(i+vec3(1,0,0)),f.x),mix(hash(i+vec3(0,1,0)),hash(i+vec3(1,1,0)),f.x),f.y),mix(mix(hash(i+vec3(0,0,1)),hash(i+vec3(1,0,1)),f.x),mix(hash(i+vec3(0,1,1)),hash(i+vec3(1,1,1)),f.x),f.y),f.z);}
float fbm(vec3 p){float a=.5,s=0.;for(int k=0;k<5;k++){s+=a*noise(p);p=p*2.07+vec3(1.7,9.2,3.1);a*=.5;}return s;}
void main(){
vec2 a=(gl_FragCoord.xy-ctr)/sc;vec3 d;
if(proj<.5)d=normalize(vec3(a,1.));else{float s=dot(a,a);d=vec3(4.*a,4.-s)/(4.+s);}
vec3 w=normalize(Ci*d);
float ml=texture2D(MW,vec2(.5-atan(w.y,w.x)/6.2831853,.5-asin(clamp(w.z,-1.,1.))/3.1415927)).r;ml*=ml;
float alt=gnd>.5?asin(clamp(dot(w,zen),-1.,1.)):0.;
vec3 col=gnd>.5?mix(hc,zc,pow(clamp(alt/1.2,0.,1.),.5)):mix(hc,zc,gl_FragCoord.y/res.y);
float ext=gnd>.5?smoothstep(-.02,.35,alt)*.8+.2:1.;
vec3 mwc=ml*mix(vec3(.3,.52,1.),vec3(.8,.87,1.),smoothstep(.08,.75,ml));
col+=mwc*mwA*ext;
float sd=dot(w,sunD),sp=max(sd,0.);
if(space>.5)col+=sunA*(vec3(1.,.97,.9)*(smoothstep(.99996,.99999,sd)*6.+pow(sp,4000.)*1.5+pow(sp,300.)*.3)+vec3(1.,.82,.62)*pow(sp,30.)*.1);
else col+=sunA*vec3(1.,.72,.48)*(pow(sp,5.)*.3+pow(sp,80.)*.4+pow(sp,2000.)*.8);
if(mG>0.){float r=length(gl_FragCoord.xy-mC)/mR;if(r>1.)col+=vec3(.92,.9,.84)*mG*(exp(-(r-1.)*6.)*.07+exp(-(r-1.)*1.5)*.025);}
if(earthR>0.){float ce=dot(w,earthD),se=sin(earthR);
if(ce>cos(earthR*1.3)){vec3 U=normalize(cross(earthD,abs(earthD.z)<.95?vec3(0.,0.,1.):vec3(1.,0.,0.))),V=cross(earthD,U);
vec2 q=vec2(dot(w,U),dot(w,V))/se;float rr=length(q);
if(rr<1.){float z=sqrt(1.-rr*rr);vec3 n=normalize(q.x*U+q.y*V-z*earthD);float lam=dot(n,sunD);
float lo=atan(n.y,n.x)-gmst,la=asin(clamp(n.z,-1.,1.));vec3 ef=vec3(cos(la)*cos(lo),cos(la)*sin(lo),n.z);
float land=smoothstep(.53,.57,fbm(ef*2.2+vec3(4.1,1.3,.7)));
vec3 sf=mix(vec3(.02,.09,.26),mix(vec3(.18,.28,.1),vec3(.52,.42,.27),smoothstep(.55,.7,fbm(ef*7.))),land);
sf=mix(sf,vec3(.92,.95,1.),smoothstep(.78,.86,abs(n.z)));
float cl=smoothstep(.48,.7,fbm(ef*4.3+vec3(gmst*.02,2.,0.)));sf=mix(sf,vec3(.96),cl*.9);
vec3 ec=sf*smoothstep(-.05,.15,lam)*max(lam,0.)*1.7+vec3(.3,.5,1.)*pow(1.-z,2.)*smoothstep(-.2,.3,lam)*.7;
col=mix(col,ec,clamp((1.-rr)*se/pxa,0.,1.));}
else col+=vec3(.35,.58,1.)*exp(-(rr-1.)*18.)*.35*smoothstep(-.3,.4,dot(normalize(q.x*U+q.y*V),sunD));}}
if(gnd>.5&&alt<0.){vec3 E=cross(nrt,zen);float we=dot(w,E),wn=dot(w,nrt),wu=max(-dot(w,zen),.012);
vec2 q=vec2(we,wn)/wu;float fp=pxa/(wu*wu);
float t0=smoothstep(1.4,.15,fp),t1=smoothstep(.3,.03,fp);
float tx=mix(.5,fbm(vec3(q*.22,1.7)),t0)*.62+mix(.5,fbm(vec3(q*1.4,4.2)),t1)*.38;
vec3 soil=mix(vec3(.105,.08,.05),vec3(.06,.082,.048),smoothstep(.35,.65,tx));
soil*=(.7+.55*tx)*(1.-.35*smoothstep(-.3,-1.4,alt));soil+=hc*.18*exp(alt*7.);
col=mix(col,soil,.56+.12*smoothstep(0.,-.5,alt));
vec2 gq=abs(fract(q*.5+.5)-.5)*2.;float gw=pxa/wu*1.6;
float grid=max(1.-smoothstep(0.,gw,gq.x),1.-smoothstep(0.,gw,gq.y))*smoothstep(.6,.12,fp)*smoothstep(-.04,-.24,alt);
col+=vec3(.75,.66,.5)*grid*.05;
col+=vec3(.75,.72,.62)*.07*(1.-smoothstep(0.,pxa*1.6,-alt));
col+=hc*.3*exp(alt*28.);}
gl_FragColor=vec4(col,1.);}
