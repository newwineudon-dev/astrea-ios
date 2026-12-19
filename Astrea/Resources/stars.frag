precision mediump float;varying vec3 vc;varying float vi,vk,vs;
void main(){vec2 q=gl_PointCoord*2.-1.;float r=length(q);if(r>1.)discard;
float core=exp(-r*r/(vs*vs)*2.2);
float halo=vk*(exp(-r/(vs*.9))*.22+(exp(-abs(q.x)/(vs*.12))+exp(-abs(q.y)/(vs*.12)))*exp(-r*2.6)*.16);
float i=(core+halo)*vi*(1.-smoothstep(.7,1.,r));
gl_FragColor=vec4(mix(vc,vec3(1.),core*.45)*i,i);}
