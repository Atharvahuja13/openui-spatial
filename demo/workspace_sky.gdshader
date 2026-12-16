shader_type sky;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7)))*43758.5453);
}

void sky() {
	vec3 gaze = EYEDIR;
	float level = clamp(gaze.y * 2.4 + .27, 0., 1.);
	vec3 expanse = mix(vec3(.115,.13,.234), vec3(.024,.021,.085), level);
	expanse += vec3(.088,.037,.163)*exp(-pow((gaze.y-.10)*5.9,2.));
	expanse += vec3(.023,.047,.119)*exp(-pow((gaze.y-.24)*8.0,2.));
	vec2 coords = vec2(atan(gaze.z,gaze.x)*150.,gaze.y*181.);
	vec2 cell=floor(coords);
	float magnitude=hash(cell);
	vec2 center=vec2(hash(cell+vec2(3,5)),hash(cell+vec2(8,1)))*.55+.22;
	float star=(1.-smoothstep(.028,.100,distance(fract(coords),center)))*step(.972,magnitude)*smoothstep(.005,.14,gaze.y);
	expanse += vec3(.57,.57,.89)*star*.63;
	COLOR=expanse;
}
