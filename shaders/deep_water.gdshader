shader_type sky;
// The deep sea's sky: open water all round (see deep_sky.gdshaderinc).

#include "res://shaders/deep_sky.gdshaderinc"

void sky() {
	COLOR = deep_sky(EYEDIR);
}
