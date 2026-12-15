// Tunnel width 18 m, roof 7 m above deck. Leave a small overlap in
// the walls for the error between the 10 m path and 5 m deck samples.
bool inside_tunnel(vec2 relative, float valid) {
	return valid > 0.999 && relative.y > 0.02 && relative.y < 7.25 && abs(relative.x) < 9.25;
}
