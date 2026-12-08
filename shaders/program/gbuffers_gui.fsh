// BetaSharp GUI program: gives menus, the HUD and container screens the same CRT / VHS look as the world.
// Effects that warp the whole frame (distortion, screen tear, bloom) need the finished screen and are left out.
#include "/shader.h"
#include "/common/hash.glsl"

uniform sampler2D u_Texture;
uniform int u_UseTexture;
uniform float frameTimeCounter;
uniform float viewWidth;
uniform float viewHeight;

varying vec2 texcoord_vs;
varying vec4 color;
varying vec4 texBounds;

uniform int u_TextureId;
uniform vec2 u_TextureSize;

// The IDs gui.properties gives GUI textures.
const int GUI_ID_TEXT = 1;
const int GUI_ID_PIXELATED = 2;
const int GUI_ID_SPRITES = 3;
const int GUI_ID_OVERLAYS = 4;

#ifdef GUI_EFFECTS
#endif

#if COLOR_DITERING == 1
	float ditter() // bayer 2x2, in the world's render pixels
	{
		ivec2 ip = ivec2(mod(gl_FragCoord.xy / float(RENDER_PIXEL_SIZE), 2.0));
		int index = ip.x + ip.y * 2;
		if (index == 0) return 0.0;
		if (index == 1) return 0.5;
		if (index == 2) return 0.75;
		return 0.25;
	}
#elif COLOR_DITERING == 2
	float ditter() // bayer 4x4, in the world's render pixels
	{
		vec2 p = mod(floor(gl_FragCoord.xy / float(RENDER_PIXEL_SIZE)), 4.0);
		// Builds the 4x4 Bayer value from two 2x2 levels.
		vec2 hi = floor(p / 2.0);
		vec2 lo = mod(p, 2.0);
		float b2lo = lo.x * 2.0 + lo.y * 3.0 - lo.x * lo.y * 4.0;
		float b2hi = hi.x * 2.0 + hi.y * 3.0 - hi.x * hi.y * 4.0;
		return (b2lo * 4.0 + b2hi) / 16.0;
	}
#endif

// bias moves the mipmap level the texture is read at; a large negative bias reads the full-size texture.
vec4 sampleGui(vec2 uv, float bias)
{
	return u_UseTexture != 0 ? texture2D(u_Texture, uv, bias) : vec4(1.0);
}

void main()
{

	vec2 texcoord = texcoord_vs;
	float mipBias = 0.0;

#ifdef GUI_EFFECTS
	#if RENDER_PIXEL_SIZE > 1 && GUI_PIXEL != -1
		// Pixelates in texels, not screen pixels: each cell is a whole number of texels, as close to RENDER_PIXEL_SIZE
		// screen pixels as that allows. A screen grid drifts against the texture wherever a quad stretches or repeats
		// it; a texel grid follows the texture, so split sprites and repeating backgrounds stay seamless. Where one
		// texel already covers RENDER_PIXEL_SIZE screen pixels or more, a cell is one texel and nothing changes.
		// Derivatives are taken outside the branch, as GLSL requires.
		vec2 uvPerPixelX = dFdx(texcoord_vs);
		vec2 uvPerPixelY = dFdy(texcoord_vs);
		#if GUI_PIXEL > 0
		if (u_TextureSize.x > 0.0)
		#else
		if (u_TextureId == GUI_ID_PIXELATED && u_TextureSize.x > 0.0)
		#endif
		{
			// Screen pixels one texel covers, along u and v, rounded to whole pixels: the derivatives carry float
			// error that changes with screen position, and unrounded it tips the cell size one way or the other
			// from one spot to the next.
			vec2 uvPerPixel = vec2(abs(uvPerPixelX.x) + abs(uvPerPixelY.x), abs(uvPerPixelX.y) + abs(uvPerPixelY.y));
			vec2 texelPixels = max(floor(1.0 / (uvPerPixel * u_TextureSize) + 0.5), 1.0);

			// Whole texels per cell, nearest to RENDER_PIXEL_SIZE screen pixels; a tie, such as 3 pixels over
			// 2-pixel texels, takes the larger. Both values are whole numbers, so this is exact.
			vec2 cell = max(floor((float(RENDER_PIXEL_SIZE) + floor(texelPixels / 2.0)) / texelPixels), 1.0);

			// The centre of the cell's first texel, kept inside the quad's texels so a cell that starts in the next
			// sprite of the atlas samples this one. Sprite edges fall on whole texels, so the bounds are rounded
			// rather than floored and ceiled, which float error would push one texel out.
			vec2 texel = floor(texcoord * u_TextureSize / cell) * cell + 0.5;
			vec2 firstTexel = floor(texBounds.xy * u_TextureSize + 0.5) + 0.5;
			vec2 lastTexel = max(firstTexel, floor(texBounds.zw * u_TextureSize + 0.5) - 0.5);
			texcoord = clamp(texel, firstTexel, lastTexel) / u_TextureSize;

			// The GPU picks a mipmap level from how far texcoord moves between neighbouring pixels. Snapped, it
			// stands still inside a cell and jumps a whole cell at its edge, which reads as a far smaller
			// texture there and draws a faded line along every cell edge of a mipmapped texture such as
			// terrain.png. Read the full-size texture instead.
			mipBias = -16.0;
		}
	#endif
#endif

	vec4 base = sampleGui(texcoord, mipBias);

	vec4 outColor = color * base;

#ifdef GUI_EFFECTS
	vec3 sum = outColor.rgb;
	vec2 screen = gl_FragCoord.xy / vec2(viewWidth, viewHeight);

	float time8 = mod(frameTimeCounter * 7.987, 8192.0);
	float v = hash(screen, time8);
	float v2 = hash(screen, time8 + 456.789);

	#if defined(BNW_PRE_TINT) && defined(GUI_TINT) && BNW != -1
		sum = mix(sum, vec3((sum.r + sum.g + sum.b) / 3.0), BNW_F);
	#endif

	#if defined(GUI_TINT)
		sum *= vec3(TINT_RED_F, TINT_GREEN_F, TINT_BLUE_F);
	#endif

	#if GRAIN_INTENSITY != -1
		sum += sum * (0.5 - v) * GRAIN_INTENSITY_F;
	#endif

	#if !defined(BNW_PRE_TINT) && defined(GUI_TINT) && BNW != -1
		sum = mix(sum, vec3((sum.r + sum.g + sum.b) / 3.0), BNW_F);
	#endif

	// Half the world's static, so text stays readable.
	float guiStatic = STATIC_F * 0.5;
	if (v < guiStatic)
	{
		float sv = (guiStatic + 0.5) * v2;
		sum = (sum + vec3(sv)) * (1.0 - guiStatic) + vec3(v * guiStatic);
	}

	#if SATURATION != -1
		float luma = dot(sum, vec3(0.299, 0.587, 0.114));
		sum = luma + (sum - luma) * SATURATION_F;
	#endif

	#if COLOR_RESOLUTION == 1
		#if COLOR_DITERING == -1
			float threshold = 0.5;
		#else
			float threshold = ditter();
		#endif
		sum = vec3(dot(sum, vec3(0.299, 0.587, 0.114)) * 1.01 - 0.1 > threshold ? 1.0 : 0.0);
	#elif COLOR_RESOLUTION != 256
		#if COLOR_DITERING == -1
			sum = floor(sum * float(COLOR_RESOLUTION)) / float(COLOR_RESOLUTION - 1);
		#elif COLOR_RESOLUTION <= 4
			sum = floor((sum * 0.9 + 0.1) * float(COLOR_RESOLUTION) + ditter() - 0.5) / float(COLOR_RESOLUTION - 1);
		#else
			sum = floor(sum * float(COLOR_RESOLUTION) + ditter() - 0.5) / float(COLOR_RESOLUTION - 1);
		#endif
	#endif

	#if SCANLINE_INTENSITY != -1
		#if SCANLINE_PIXEL_SIZE > 1
			float scanline = sin(gl_FragCoord.y * 1.57079632679 / float(SCANLINE_PIXEL_SIZE * 2));
			float scanlineM = scanline * scanline * SCANLINE_INTENSITY_F;
			sum *= scanline > 0.0 ? 1.0 + scanlineM : 1.0 - scanlineM;
		#else
			float scanline = mod(gl_FragCoord.y, 2.0);
			#if SCANLINE_INTENSITY >= 100
				if (scanline > 1.0) scanline *= SCANLINE_INTENSITY_F;
			#else
				if (scanline > 1.0) scanline = 1.0 + SCANLINE_INTENSITY_F / 2.0;
				else scanline += 0.5 - SCANLINE_INTENSITY_F / 2.0;
			#endif
			sum *= scanline;
		#endif
	#endif

	#if DARK_EDGES >= 0
		float a = screen.x * 100.0 - float(DARK_EDGES);
		sum = max(sum, 0.0);
		sum *= min(a * 3.0 + v * 0.2, 2.0) - min(a * a + v2 * 0.2, 1.0);
		a = (1.0 - screen.x) * 150.0 - float(int(float(DARK_EDGES) * 1.5));
		sum *= min(a + v2 * 0.2, 1.0);
	#endif

	outColor.rgb = sum;
#endif

	gl_FragColor = outColor;
}
