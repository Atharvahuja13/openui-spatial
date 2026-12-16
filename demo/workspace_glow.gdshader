shader_type canvas_item;
render_mode unshaded;

uniform int treatment = 0;
uniform vec4 tint : source_color = vec4(.47,.25,1.,1.);
uniform vec2 dimensions = vec2(920.,380.);
float glow(vec2 uv, vec2 p, vec2 s) {
	vec2 d = (uv-p)*s;
	return exp(-dot(d,d));
}
float rounded(vec2 uv, vec2 center, vec2 bounds, float radius) {
	vec2 p = abs(uv-center)-bounds+radius;
	return length(max(p,0.0))+min(max(p.x,p.y),0.0)-radius;
}
void fragment() {
	vec2 uv=UV;
	vec3 base=vec3(.025,.027,.047);
	float alpha=1.0;
	if (treatment==0) {
		base += vec3(.057,.023,.117)*glow(uv,vec2(.97,1.04),vec2(3.8,6.0));
		base += vec3(.030,.016,.082)*glow(uv,vec2(.017,1.0),vec2(6.0,5.0));
		base += vec3(.021,.018,.039)*glow(uv,vec2(.54,.24),vec2(2.1,1.8));
	} else if (treatment==1) {
		base=vec3(.037,.042,.084);
		base+=vec3(.071,.040,.24)*glow(uv,vec2(.74,.55),vec2(3.6,2.4));
		base+=vec3(.016,.103,.245)*glow(uv,vec2(.63,.88),vec2(5.6,6.5));
		base+=vec3(.073,.021,.159)*glow(uv,vec2(.98,.92),vec2(3.8,4.5));
		float floor_mask=smoothstep(.61,.92,uv.y);
		float depth=max(.070,uv.y-.575);
		vec2 grid=vec2((uv.x-.59)/depth*18.0,(1.0/depth)*3.2);
		vec2 fract_grid=abs(fract(grid)-.5);
		vec2 slope=clamp(fwidth(grid),vec2(.003),vec2(.33));
		vec2 lines=1.0-smoothstep(slope*.32,slope*.96,fract_grid);
		float grid_mask=max(lines.x*.64,lines.y*.43);
		base+=vec3(.13,.12,.34)*grid_mask*floor_mask*(1.0-smoothstep(.31,.62,abs(uv.x-.54)));
		float ridge=.88 + sin(uv.x*11.+.72)*.028+sin(uv.x*24.+.94)*.015;
		base+=vec3(.37,.15,.71)*exp(-abs(uv.y-ridge)*38.)*.29;
		for (int i=0;i<3;i++) {
			float k=float(i);
			vec2 q=(uv-vec2(.69,.80-k*.042))*vec2(1.20,1.);
			q.y+=q.x*.24;
			float d=rounded(q,vec2(0.),vec2(.195,.077),.027);
			vec3 c=mix(vec3(.60,.25,1.0),vec3(.21,.66,1.0),smoothstep(-.23,.24,q.x));
			base+=c*(exp(-abs(d)*75.)*.27+exp(-abs(d)*240.)*.26);
			base+=c*(1.-smoothstep(-.054,.012,d))*.065;
		}
		alpha=1.-smoothstep(-.0005,.001,rounded(uv*dimensions,dimensions*.5,dimensions*.5,21.));
	} else if (treatment==2) {
		base=mix(vec3(.072,.047,.134),tint.rgb*.57,uv.x*.66);
		base+=tint.rgb*.19*glow(uv,vec2(.16,.18),vec2(4.0,7.0));
		base+=vec3(.047,.09,.18)*glow(uv,vec2(.95,.82),vec2(4.0,5.));
		alpha=1.-smoothstep(-.001,.002,rounded(uv*dimensions,dimensions*.5,dimensions*.5,12.));
	} else if (treatment==3) {
		base=mix(vec3(.086,.07,.16),tint.rgb*.40,uv.x*.70);
		for (int j=0;j<6;j++) {
			float k=float(j);
			float edge=.66+sin(uv.x*6.1+k*.22)*.17-.07*uv.x+k*.043;
			base+=mix(tint.rgb,vec3(.29,.56,1.),uv.x)*exp(-abs(uv.y-edge)*48.)*(.17+k*.016);
		}
		alpha=1.-smoothstep(-.001,.002,rounded(uv*dimensions,dimensions*.5,dimensions*.5,17.));
	} else if (treatment==4) {
		base=mix(vec3(.47,.21,.93),vec3(.34,.68,.99),smoothstep(.1,1.,uv.x));
		base+=vec3(.15,.08,.11)*glow(uv,vec2(.1,.0),vec2(2.6,8.2));
		alpha=1.-smoothstep(-.001,.002,rounded(uv*dimensions,dimensions*.5,dimensions*.5,11.));
	}
	COLOR=vec4(base,alpha);
}
