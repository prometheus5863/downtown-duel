// The time of day for everything that shines. Set by scripts/twin/light.gd; opening hours are the same sums as in scripts/twin/facade.gd.
global uniform float twin_night;             // 0 day .. 1 night
global uniform float twin_slot;              // half hours since midnight
// how many windows have a light on
float lit_share() { float h = twin_slot * 0.5; return twin_night * (h < 5.0 ? 0.05 : h < 9.0 ? 0.30 : h < 21.5 ? 0.60 : mix(0.60, 0.07, clamp((h - 21.5) / 2.0, 0.0, 1.0))); }
// r = the dice of a shop front
bool shop_open(float r, float slot) { float a = fract(r * 173.0), b = fract(r * 311.0); return r > 0.42 && (b > 0.93 || (slot >= floor(13.0 + 6.0 * a) && slot < floor(40.0 + 5.0 * b))); }
