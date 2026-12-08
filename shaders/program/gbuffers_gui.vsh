// BetaSharp GUI program: draws menus, the HUD and container screens.
attribute vec2 a_Position;
attribute vec2 a_TexCoord;
attribute vec4 a_Color;
// The smallest u and v, then the largest, of the quad's texture coordinates.
attribute vec4 a_TexBounds;

uniform mat4 u_Projection;

varying vec2 texcoord_vs;
varying vec4 color;
varying vec4 texBounds;

void main()
{
	gl_Position = u_Projection * vec4(a_Position, 0.0, 1.0);
	texcoord_vs = a_TexCoord;
	color = a_Color;
	texBounds = a_TexBounds;
}
