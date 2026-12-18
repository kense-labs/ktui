// HSL uses fractions. HSLuv uses percentages and a D65 reference white.
namespace ktui;

import math;

fn clamp_unit(v: f64) -> f64 {
    if v != v || v <= 0.0 { return 0.0; }
    return if v >= 1.0 { 1.0 } else { v };
}

fn channel_byte(v: f64) -> u8 { (clamp_unit(v) * 255.0 + 0.5) as! u8 }

fn hsl_channel(h: f64, saturation: f64, lightness: f64) -> u8 {
    let k = h - floor(h / 12.0) * 12.0;
    let a = saturation * (if lightness > 0.5 { 1.0 - lightness } else { lightness });
    let v = if k < 6.0 { k - 3.0 } else { 9.0 - k };
    return channel_byte(lightness - a * (if v < -1.0 { -1.0 } else if v > 1.0 { 1.0 } else { v }));
}

fn color_from_hsl(hue: f64, saturation: f64, lightness: f64) -> Color {
    let h = hue / 30.0;
    let s = clamp_unit(saturation);
    let l = clamp_unit(lightness);
    return Color.Rgb { r: hsl_channel(h, s, l), g: hsl_channel(h + 8.0, s, l), b: hsl_channel(h + 4.0, s, l) };
}

fn srgb_byte(v: f64) -> u8 {
    if v <= 0.0031308 { return channel_byte(12.92 * v); }
    return channel_byte(1.055 * pow(v, 1.0 / 2.4) - 0.055);
}

fn color_from_hsluv(hue: f64, saturation: f64, lightness: f64) -> Color {
    let l = clamp_unit(lightness / 100.0) * 100.0;
    if l < 0.00000001 { return color_from_u32(0); }
    if l > 99.9999999 { return color_from_u32(0xFFFFFF); }
    let angle = hue * 0.017453292519943295;
    let u = 0.1978300066428368;
    let v = 0.468319994938791;
    let du = cos(angle) / (13.0 * l);
    let dv = sin(angle) / (13.0 * l);
    let f = (l + 16.0) / 116.0;
    let y = if l > 8.0 { f * f * f } else { l / 903.2962962962963 };
    let matrix = [[3.2409699419, -1.5373831776, -0.4986107603],
                  [-0.9692436363, 1.8759675015, 0.0415550574],
                  [0.0556300797, -0.2039769589, 1.0569715142]];
    // At fixed hue and lightness, each linear RGB channel is a ratio
    // of affine functions of chroma. Intersect the ray with all six cube faces.
    var limit = 1.0e12;
    var slopes = [0.0, 0.0, 0.0];
    for row, i in matrix {
        let slope = y * ((9.0 * row[0] - 3.0 * row[2]) * du + (4.0 * row[1] - 20.0 * row[2]) * dv);
        slopes[i] = slope;
        let faces = [0.0, 1.0];
        for face in faces {
            let denom = slope - 4.0 * face * dv;
            if denom == 0.0 { continue; }
            let distance = 4.0 * v * (face - y) / denom;
            if distance > 0.0 && distance < limit { limit = distance; }
        }
    }
    let chroma = limit * clamp_unit(saturation / 100.0);
    let divisor = 4.0 * (v + chroma * dv);
    var channels: u8[3] = [0, 0, 0];
    for slope, i in slopes { channels[i] = srgb_byte((4.0 * v * y + slope * chroma) / divisor); }
    return Color.Rgb { r: channels[0], g: channels[1], b: channels[2] };
}

fn accented_palette(values: u32[14]) -> AccentedPalette {
    AccentedPalette {
        color_from_u32(values[0]), color_from_u32(values[1]), color_from_u32(values[2]), color_from_u32(values[3]),
        color_from_u32(values[4]), color_from_u32(values[5]), color_from_u32(values[6]), color_from_u32(values[7]),
        color_from_u32(values[8]), color_from_u32(values[9]), color_from_u32(values[10]), color_from_u32(values[11]),
        color_from_u32(values[12]), color_from_u32(values[13]),
    }
}

fn non_accented_palette(values: u32[10]) -> NonAccentedPalette {
    NonAccentedPalette {
        color_from_u32(values[0]), color_from_u32(values[1]), color_from_u32(values[2]), color_from_u32(values[3]),
        color_from_u32(values[4]), color_from_u32(values[5]), color_from_u32(values[6]), color_from_u32(values[7]),
        color_from_u32(values[8]), color_from_u32(values[9]),
    }
}

// Okhsv conversion adapted from palette 0.7.7 (PALETTE-LICENSE.txt).
// Keep f32 arithmetic to match palette's Okhsv<f32> to Srgb<u8> path.
let OK_MATRIX: f32[3][3] = [
    [4.0767416621, -3.3077115913, 0.2309699292],
    [-1.2684380046, 2.6097574011, -0.3413193965],
    [-0.0041960863, -0.7034186147, 1.7076147010],
];

fn ok_lms(l: f32, a: f32, b: f32) -> f32[3] {
    return [l + 0.3963377774 * a + 0.2158037573 * b,
            l - 0.1055613458 * a - 0.0638541728 * b,
            l - 0.0894841775 * a - 1.2914855480 * b];
}

fn ok_dot(w: f32[3], v: f32[3]) -> f32 {
    w[0] * v[0] + w[1] * v[1] + w[2] * v[2]
}

fn ok_linear(l: f32, a: f32, b: f32) -> f32[3] {
    var v = ok_lms(l, a, b);
    for i in 3 { v[i] = v[i] * v[i] * v[i]; }
    return [ok_dot(OK_MATRIX[0], v), ok_dot(OK_MATRIX[1], v), ok_dot(OK_MATRIX[2], v)];
}

// Select the first channel to reach zero, then refine the root with Halley's method.
fn ok_saturation(a: f32, b: f32) -> f32 {
    let terms: f32[5][3] = [
        [1.19086277, 1.76576728, 0.59662641, 0.75515197, 0.56771245],
        [0.73956515, -0.45954404, 0.08285427, 0.12541070, 0.14503204],
        [1.35733652, -0.00915799, -1.15130210, -0.50559606, 0.00692167],
    ];
    let channel = if -1.88170328 * a - 0.80936493 * b > 1.0 { 0 }
        else if 1.81444104 * a - 1.19445276 * b > 1.0 { 1 } else { 2 };
    let c = terms[channel];
    let w = OK_MATRIX[channel];
    let s = c[0] + c[1] * a + c[2] * b + c[3] * (a * a) + c[4] * a * b;
    let k = ok_lms(0.0, a, b);
    var v = k;
    var d = k;
    var dd = k;
    for x, i in k {
        let p = 1.0 + s * x;
        v[i] = p * p * p;
        d[i] = 3.0 * x * (p * p);
        dd[i] = 6.0 * (x * x) * p;
    }
    let f = ok_dot(w, v);
    let df = ok_dot(w, d);
    return s - f * df / (df * df - 0.5 * f * ok_dot(w, dd));
}

fn ok_toe_inverse(x: f32) -> f32 {
    let k1: f32 = 0.206;
    let k2: f32 = 0.03;
    let k3 = (1.0 + k1) / (1.0 + k2);
    return (x * x + k1 * x) / (k3 * (x + k2));
}

fn ok_scale(l: f32, a: f32, b: f32) -> f32 {
    let v = ok_linear(l, a, b);
    var largest = v[0];
    for x in v { if x > largest { largest = x; } }
    return cbrt(1.0 / largest);
}

// Hue and saturation stay constant down each column of a value gradient.
struct OkhsvGradient { a: f32, b: f32, lightness: f32, chroma: f32, scale: f32 }

fn okhsv_gradient(hue: f32, saturation: f32) -> OkhsvGradient {
    let sat = clamp_unit(saturation) as! f32;
    if sat == 0.0 || !is_finite(hue) { return OkhsvGradient { 0.0, 0.0, 1.0, 0.0, 1.0 }; }
    let angle = hue * 0.017453292519943295;
    let a = cos(angle);
    let b = sin(angle);
    let max_s = ok_saturation(a, b);
    let l = ok_scale(1.0, max_s * a, max_s * b);
    let c = l * max_s;
    let t = c / (1.0 - l);
    let k = 1.0 - 0.5 / (c / l);
    let denom = 0.5 + t - t * k * sat;
    let lv = 1.0 - sat * 0.5 / denom;
    let cv = sat * t * 0.5 / denom;
    let lt = ok_toe_inverse(lv);
    let ct = cv * lt / lv;
    return OkhsvGradient { a, b, lv, cv, ok_scale(lt, a * ct, b * ct) };
}

fn ok_byte(x: f32) -> u8 {
    // The thresholds include palette's nearest-even rounding after libm gamma encoding.
    var lo = 0;
    var hi = SRGB_THRESHOLDS.len;
    while lo < hi {
        let mid = (lo + hi) / 2;
        if x >= SRGB_THRESHOLDS[mid] { lo = mid + 1; }
        else { hi = mid; }
    }
    return lo as u8;
}

fn at_value(g: OkhsvGradient, value: f32) -> Color {
    let v = clamp_unit(value) as! f32;
    if v == 0.0 { return color_from_u32(0); }
    let l = v * g.lightness;
    let lt = ok_toe_inverse(l);
    let c = v * g.chroma * lt / l * g.scale;
    let rgb = ok_linear(lt * g.scale, c * g.a, c * g.b);
    return Color.Rgb { ok_byte(rgb[0]), ok_byte(rgb[1]), ok_byte(rgb[2]) };
}

fn color_from_okhsv(hue: f32, saturation: f32, value: f32) -> Color {
    okhsv_gradient(hue, saturation).at_value(value)
}
