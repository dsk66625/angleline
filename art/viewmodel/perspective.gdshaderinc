// Godot 4.6 reverse-Z. Keep the camera projection in X/Y and the near plane,
// but fit the rig into the nearest 70% of the depth range. The gun still
// occludes its own moving parts. Walls cannot cut off the barrel or cuffs.
vec4 viewmodel_clip(vec4 clip) {
	clip.z = mix(clip.w, clip.z, 0.70);
	return clip;
}
