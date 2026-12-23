use super::{
    passes,
    shader::{Arguments, Color, mix, number, positive, premultiplied},
    silhouette,
};
use std::{array::from_fn, f32::consts::TAU};

const WHITE: Color = [1.; 4];
const CLEAR: Color = [0.; 4];
const GRAY: [f32; 3] = [0.2126, 0.7152, 0.0722];
const RINGS: usize = 3;
const RAYS: usize = 12;

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Kind {
    Grayscale,
    Tint,
    Shimmer,
    Noise,
    Wave,
    Ripple,
    Pixellate,
    Mosaic,
    Glow,
    Silhouette,
    Identity,
}

impl Kind {
    pub fn new(index: u32) -> Option<Self> {
        use Kind::*;
        [Grayscale, Tint, Shimmer, Noise, Wave, Ripple, Pixellate, Mosaic, Glow, Silhouette, Identity].get(index as usize).copied()
    }
}

pub struct Shade<'a> {
    pub kind: Kind,
    pub time: f32,
    pub size: [f32; 2],
    pub arguments: Arguments,
    pub starts: &'a [f32],
    pub columns: usize,
    pub passes: &'a [f32],
}

pub struct Content<'a> {
    pub pixels: &'a [[u8; 4]],
    pub columns: usize,
    pub rows: usize,
    pub origin: [f32; 2],
    pub density: [f32; 2],
}

fn floor(v: f32) -> f32 {
    let whole = v as i32 as f32;
    if whole > v { whole - 1. } else { whole }
}

fn random(x: f32, y: f32) -> f32 {
    let v = (x * 12.9898 + y * 78.233).sin() * 43_758.547;
    v - floor(v)
}

fn length([x, y]: [f32; 2]) -> f32 {
    (x * x + y * y).sqrt()
}

fn lit([r, g, b, a]: Color, change: impl Fn(usize) -> f32) -> Color {
    let channels = [r, g, b];
    let [r, g, b] = from_fn(|i| (channels[i] + change(i)).max(0.).min(a));
    [r, g, b, a]
}

fn clamped(pixels: &[[u8; 4]]) -> Vec<u8> {
    let mut out = Vec::with_capacity(pixels.len() * 4);
    for &[r, g, b, a] in pixels {
        out.extend([r.min(a), g.min(a), b.min(a), a]);
    }
    out
}

fn clamp_slice(dst: &mut [[u8; 4]], src: &[[u8; 4]]) {
    for (out, &[r, g, b, a]) in dst.iter_mut().zip(src) {
        *out = [r.min(a), g.min(a), b.min(a), a];
    }
}

fn row_span(row: &[[u8; 4]]) -> (usize, usize) {
    row.iter().position(|p| p[3] != 0).map_or((0, 0), |first| {
        let last = row.iter().rposition(|p| p[3] != 0).unwrap_or(first) + 1;
        (first, last)
    })
}

fn opaque_center(row: &[[u8; 4]]) -> (usize, usize) {
    let mid = row.len() / 2;
    if row.is_empty() || row[mid][3] != 255 {
        return (0, 0);
    }
    let lo = row[..mid].iter().rposition(|p| p[3] != 255).map_or(0, |i| i + 1);
    let hi = row[mid + 1..].iter().position(|p| p[3] != 255).map_or(row.len(), |i| mid + 1 + i);
    (lo, hi)
}

fn add_range(near: &mut [f32], source: &[f32], s_lo: usize, dx: isize, share: f32, x_lo: usize, x_hi: usize, dirty_lo: &mut usize, dirty_hi: &mut usize) {
    if x_lo < x_hi {
        let sx_lo = (x_lo as isize + dx) as usize - s_lo;
        let len = x_hi - x_lo;
        for (sum, &alpha) in near[x_lo..x_hi].iter_mut().zip(&source[sx_lo..sx_lo + len]) {
            *sum += alpha * share;
        }
        *dirty_lo = (*dirty_lo).min(x_lo);
        *dirty_hi = (*dirty_hi).max(x_hi);
    }
}

impl Content<'_> {
    fn texel(&self, x: i32, y: i32) -> Color {
        let inside = x >= 0 && y >= 0 && (x as usize) < self.columns;
        let pixel = if inside { self.pixels.get(y as usize * self.columns + x as usize) } else { None };
        pixel.map_or(CLEAR, |pixel| pixel.map(f32::from))
    }

    fn sample(&self, position: [f32; 2]) -> Color {
        let x = position[0] * self.density[0] + self.origin[0] - 0.5;
        let y = position[1] * self.density[1] + self.origin[1] - 0.5;
        if !(x > -1. && y > -1. && x < self.columns as f32 && y < self.rows as f32) {
            return CLEAR;
        }
        let (left, top) = ((x + 1.) as i32 - 1, (y + 1.) as i32 - 1);
        let (right, bottom) = (x - left as f32, y - top as f32);
        let (above, below) = ((1. - bottom) / 255., bottom / 255.);
        let mut color = CLEAR;
        for (pixel, share) in [
            (self.texel(left, top), (1. - right) * above),
            (self.texel(left + 1, top), right * above),
            (self.texel(left, top + 1), (1. - right) * below),
            (self.texel(left + 1, top + 1), right * below),
        ] {
            for (sum, v) in color.iter_mut().zip(pixel) {
                *sum += v * share;
            }
        }
        color
    }

    fn each(&self, color: impl Fn([f32; 2], Color) -> Color) -> Vec<u8> {
        let point = |index: usize, axis: usize| (index as f32 + 0.5 - self.origin[axis]) / self.density[axis];
        let mut out = vec![0; self.pixels.len() * 4];
        let rows = out.as_chunks_mut::<4>().0.chunks_exact_mut(self.columns);
        for (y, (out, row)) in rows.zip(self.pixels.chunks_exact(self.columns)).enumerate() {
            for (x, (out, pixel)) in out.iter_mut().zip(row).enumerate() {
                let [r, g, b, a] = color([point(x, 0), point(y, 1)], pixel.map(|v| f32::from(v) / 255.)).map(|v| (v * 255. + 0.5) as u8);
                *out = [r.min(a), g.min(a), b.min(a), a];
            }
        }
        out
    }
}

impl Shade<'_> {
    fn number(&self, index: usize, fallback: f32) -> f32 {
        number(self.arguments[index][0], fallback)
    }

    pub fn sign(&self, key: &mut Vec<u32>) {
        key.extend([self.kind as u32, self.time.to_bits(), self.columns as u32, self.starts.len() as u32, self.passes.len() as u32]);
        key.extend(self.size.iter().chain(self.arguments.as_flattened()).chain(self.starts).chain(self.passes).map(|v| v.to_bits()));
    }

    pub fn moves(&self) -> bool {
        self.time != 0.
    }

    pub fn finest(&self) -> f32 {
        let blurred = passes::finest(&passes::read(self.passes), self.kind != Kind::Identity);
        match self.kind {
            Kind::Silhouette => silhouette::finest(&self.arguments),
            _ => blurred,
        }
    }

    pub fn draw(&self, content: &Content<'_>) -> Option<Vec<u8>> {
        let usable = content.columns > 0 && content.pixels.len() == content.columns * content.rows;
        if !usable || !content.density.iter().chain(&self.size).all(|v| v.is_finite() && *v > 0.) || !content.origin.iter().all(|v| v.is_finite()) {
            return None;
        }
        let shaded = match self.kind {
            Kind::Grayscale => {
                let amount = self.arguments[0][0].clamp(0., 1.);
                content.each(|_, [r, g, b, a]| {
                    let gray = r * GRAY[0] + g * GRAY[1] + b * GRAY[2];
                    mix([r, g, b, a], [gray, gray, gray, a], amount)
                })
            }
            Kind::Tint => {
                let ([r, g, b, _], amount) = (premultiplied(self.arguments[0], CLEAR), self.number(1, 1.).clamp(0., 1.));
                content.each(|_, color| mix(color, [r * color[3], g * color[3], b * color[3], color[3]], amount))
            }
            Kind::Shimmer => self.shimmer(content),
            Kind::Noise => {
                let (amount, tick) = (self.number(0, 0.08).clamp(0., 1.), (self.time * 24.).floor());
                content.each(|position, color| {
                    let [x, y]: [f32; 2] = from_fn(|i| floor(position[i] * content.density[i]) + tick);
                    let grain = (random(x, y) - 0.5) * amount * color[3];
                    lit(color, |_| grain)
                })
            }
            Kind::Wave if content.pixels.len() == 1 => self.wave_pixel(content),
            Kind::Wave if content.rows >= 2 => self.wave_columns(content),
            Kind::Wave => {
                let (height, length, speed) = (self.number(0, 4.), self.number(1, 40.), self.number(2, 2.));
                content.each(|[x, y], _| content.sample([x, y + (x / length * TAU + self.time * speed).sin() * height]))
            }
            Kind::Ripple => self.ripple(content),
            Kind::Pixellate if content.pixels.len() == 1 => {
                let cell = self.number(0, 6.);
                let position = from_fn(|axis| (0.5 - content.origin[axis]) / content.density[axis]);
                let [r, g, b, a] = content.sample(position.map(|v| (floor(v / cell) + 0.5) * cell)).map(|v| (v * 255. + 0.5) as u8);
                vec![r.min(a), g.min(a), b.min(a), a]
            }
            Kind::Pixellate => {
                let cell = self.number(0, 6.);
                if content.columns >= 4 && content.rows >= 4 && cell.is_finite() && cell > 0.
                    && content.density.iter().all(|density| cell * density >= 3.)
                {
                    Self::pixellate_blocks(content, cell)
                } else {
                    content.each(|position, _| content.sample(position.map(|v| (floor(v / cell) + 0.5) * cell)))
                }
            }
            Kind::Mosaic => self.mosaic(content),
            Kind::Glow => self.glow(content),
            Kind::Silhouette => silhouette::draw(content, &self.arguments),
            Kind::Identity => content.pixels.as_flattened().to_vec(),
        };
        let passes = passes::read(self.passes);
        if passes.is_empty() {
            return Some(shaded);
        }
        Some(passes::draw(shaded.as_chunks().0, content.columns, content.origin, content.density, self.size, &passes))
    }

    fn wave_pixel(&self, content: &Content<'_>) -> Vec<u8> {
        let (height, length, speed) = (self.number(0, 4.), self.number(1, 40.), self.number(2, 2.));
        let [x, y] = from_fn(|axis| (0.5 - content.origin[axis]) / content.density[axis]);
        let y = y + (x / length * TAU + self.time * speed).sin() * height;
        let [r, g, b, a] = content.sample([x, y]).map(|v| (v * 255. + 0.5) as u8);
        vec![r.min(a), g.min(a), b.min(a), a]
    }

    fn wave_columns(&self, content: &Content<'_>) -> Vec<u8> {
        let (height, length, speed) = (self.number(0, 4.), self.number(1, 40.), self.number(2, 2.));
        let column = |x: usize| {
            let x = (x as f32 + 0.5 - content.origin[0]) / content.density[0];
            (x, (x / length * TAU + self.time * speed).sin() * height)
        };
        let mut local = [(0., 0.); 64];
        let heap;
        let columns = if content.columns <= local.len() {
            let columns = &mut local[..content.columns];
            for (x, value) in columns.iter_mut().enumerate() {
                *value = column(x);
            }
            &*columns
        } else {
            heap = (0..content.columns).map(column).collect::<Vec<_>>();
            &heap
        };
        let mut out = vec![0; content.pixels.len() * 4];
        for (y, row) in out.as_chunks_mut::<4>().0.chunks_exact_mut(content.columns).enumerate() {
            let y = (y as f32 + 0.5 - content.origin[1]) / content.density[1];
            for (pixel, &(x, dy)) in row.iter_mut().zip(columns) {
                let [r, g, b, a] = content.sample([x, y + dy]).map(|v| (v * 255. + 0.5) as u8);
                *pixel = [r.min(a), g.min(a), b.min(a), a];
            }
        }
        out
    }

    #[inline(never)]
    fn pixellate_blocks(content: &Content<'_>, cell: f32) -> Vec<u8> {
        let center = |v: f32| (floor(v / cell) + 0.5) * cell;
        let at = |index: usize, axis: usize| center((index as f32 + 0.5 - content.origin[axis]) / content.density[axis]);
        let mut out = vec![0; content.pixels.len() * 4];
        let pixels = out.as_chunks_mut::<4>().0;
        let mut previous = None;
        for row in 0..content.rows {
            let y = at(row, 1);
            let start = row * content.columns;
            if previous == Some(y.to_bits()) {
                pixels.copy_within(start - content.columns..start, start);
            } else {
                let line = &mut pixels[start..start + content.columns];
                let mut from = 0;
                while from < line.len() {
                    let x = at(from, 0);
                    let mut to = from + 1;
                    while to < line.len() && at(to, 0).to_bits() == x.to_bits() {
                        to += 1;
                    }
                    let [r, g, b, a] = content.sample([x, y]).map(|v| (v * 255. + 0.5) as u8);
                    line[from..to].fill([r.min(a), g.min(a), b.min(a), a]);
                    from = to;
                }
                previous = Some(y.to_bits());
            }
        }
        out
    }

    fn shimmer(&self, content: &Content<'_>) -> Vec<u8> {
        const SLANT: f32 = 0.3;
        let (light, width, period) = (premultiplied(self.arguments[0], WHITE), self.number(1, 0.35), self.number(2, 1.6));
        let span = (self.size[0] + self.size[1] * SLANT).max(1.);
        let turn = self.time / period;
        let band = (turn - turn.floor()) * (1. + 2. * width) - width;
        content.each(|[x, y], color| {
            let far = (((x + y * SLANT) / span - band).abs() / width).clamp(0., 1.);
            let share = (1. - far * far * (3. - 2. * far)) * 0.6 * color[3];
            lit(color, |i| light[i] * share)
        })
    }

    fn ripple(&self, content: &Content<'_>) -> Vec<u8> {
        let [x, y, given, _] = self.arguments[0];
        let origin = if given > 0. { [x, y] } else { self.size.map(|v| v / 2.) };
        let (height, frequency, decay) = (self.number(1, 12.), self.number(2, 15.), self.number(3, 8.));
        let (speed, elapsed) = (self.number(4, 1200.), self.time % self.number(5, 1.2));
        content.each(|position, color| {
            let away: [f32; 2] = from_fn(|i| position[i] - origin[i]);
            let far = length(away);
            let t = elapsed - far / speed;
            if t <= 0. {
                return color;
            }
            let rise = (frequency * t).sin() * (-decay * t).exp();
            let push = if far > 0. { height * rise / far } else { 0. };
            let color = content.sample(from_fn(|i| position[i] + away[i] * push));
            lit(color, |_| 0.3 * rise * color[3])
        })
    }

    fn mosaic(&self, content: &Content<'_>) -> Vec<u8> {
        let grid: [f32; 2] = from_fn(|i| self.arguments[0][i].floor().max(1.));
        let (step, coarse, fine) = (self.number(1, 0.08), positive(self.arguments[2][0], 2.), positive(self.arguments[2][1], 4.));
        let cell: [f32; 2] = from_fn(|i| self.size[i] / grid[i]);
        let rows = self.starts.len().checked_div(self.columns).unwrap_or(0);
        let blocks_ok = [coarse, fine].into_iter().all(|parts| {
            parts.is_finite()
                && cell.iter().zip(self.arguments[3]).all(|(&size, shift)| {
                    let block = size / parts;
                    block.is_finite() && block > 0. && (shift * block).is_finite()
                })
        });
        if grid.iter().all(|v| v.is_finite()) && cell.iter().all(|v| v.is_finite() && *v > 0.) && blocks_ok {
            return self.mosaic_spans(content, grid, cell, rows);
        }
        content.each(|position, color| {
            let index: [f32; 2] = from_fn(|i| floor(position[i] / cell[i]).max(0.).min(grid[i] - 1.));
            let start = if rows > 0 {
                let at = |i: usize, count: usize| (((index[i] + 0.5) / grid[i] * count as f32) as usize).min(count - 1);
                self.starts[at(1, rows) * self.columns + at(0, self.columns)]
            } else {
                0.
            };
            let stage = (self.time - start) / step;
            if stage < 0. {
                return CLEAR;
            }
            if stage >= 2. {
                return color;
            }
            let parts = if stage < 1. { coarse } else { fine };
            content.sample(from_fn(|i| {
                let block = cell[i] / parts;
                let shift = self.arguments[3][i] * block;
                (floor((position[i] - shift) / block) + 0.5) * block + shift
            }))
        })
    }

    #[inline(never)]
    fn mosaic_spans(&self, content: &Content<'_>, grid: [f32; 2], cell: [f32; 2], rows: usize) -> Vec<u8> {
        let (step, coarse, fine) = (self.number(1, 0.08), positive(self.arguments[2][0], 2.), positive(self.arguments[2][1], 4.));
        let point = |index: usize, axis: usize| (index as f32 + 0.5 - content.origin[axis]) / content.density[axis];
        let cell_at = |pos: f32, axis: usize| floor(pos / cell[axis]).max(0.).min(grid[axis] - 1.);
        let start_at = |index: f32, axis: usize, count: usize| (((index + 0.5) / grid[axis] * count as f32) as usize).min(count - 1);
        let sample_at = |pos: f32, block: f32, shift: f32| (floor((pos - shift) / block) + 0.5) * block + shift;
        let block_x = [cell[0] / coarse, cell[0] / fine];
        let block_y = [cell[1] / coarse, cell[1] / fine];
        let shift_x = [self.arguments[3][0] * block_x[0], self.arguments[3][0] * block_x[1]];
        let shift_y = [self.arguments[3][1] * block_y[0], self.arguments[3][1] * block_y[1]];
        let mut runs = Vec::new();
        if rows > 0 {
            let mut from = 0;
            while from < content.columns {
                let ix = cell_at(point(from, 0), 0);
                let col = start_at(ix, 0, self.columns);
                let mut to = from + 1;
                while to < content.columns && cell_at(point(to, 0), 0).to_bits() == ix.to_bits() {
                    to += 1;
                }
                runs.push((from, to, col));
                from = to;
            }
        } else {
            let stage = self.time / step;
            if stage < 0. {
                return vec![0; content.pixels.len() * 4];
            }
            if stage >= 2. {
                return clamped(content.pixels);
            }
            runs.push((0, content.columns, 0));
        }
        let mut out = vec![0; content.pixels.len() * 4];
        let pixels = out.as_chunks_mut::<4>().0;
        let mut prev: Option<(u32, u32, u32)> = None;
        for y in 0..content.rows {
            let py = point(y, 1);
            let (iy_bits, row_offset) = if rows > 0 {
                let iy = cell_at(py, 1);
                (iy.to_bits(), start_at(iy, 1, rows) * self.columns)
            } else {
                (0, 0)
            };
            let sy = [sample_at(py, block_y[0], shift_y[0]), sample_at(py, block_y[1], shift_y[1])];
            let sy_bits = [sy[0].to_bits(), sy[1].to_bits()];
            let row_start = y * content.columns;
            let src_row = &content.pixels[row_start..row_start + content.columns];
            let same_row = prev.filter(|&(prev_iy, _, _)| prev_iy == iy_bits);
            for &(from, to, col) in &runs {
                let start = if rows > 0 { self.starts[row_offset + col] } else { 0. };
                let stage = (self.time - start) / step;
                if stage < 0. {
                    continue;
                }
                if stage >= 2. {
                    clamp_slice(&mut pixels[row_start + from..row_start + to], &src_row[from..to]);
                    continue;
                }
                let tier = usize::from(!(stage < 1.));
                if same_row.is_some_and(|(_, c, f)| [c, f][tier] == sy_bits[tier]) {
                    let prev_start = row_start - content.columns;
                    pixels.copy_within(prev_start + from..prev_start + to, row_start + from);
                    continue;
                }
                let (bx, shx, sample_y) = (block_x[tier], shift_x[tier], sy[tier]);
                let line = &mut pixels[row_start..row_start + content.columns];
                let mut x = from;
                while x < to {
                    let sx = sample_at(point(x, 0), bx, shx);
                    let sx_bits = sx.to_bits();
                    let mut end = x + 1;
                    while end < to && sample_at(point(end, 0), bx, shx).to_bits() == sx_bits {
                        end += 1;
                    }
                    let [r, g, b, a] = content.sample([sx, sample_y]).map(|v| (v * 255. + 0.5) as u8);
                    line[x..end].fill([r.min(a), g.min(a), b.min(a), a]);
                    x = end;
                }
            }
            prev = Some((iy_bits, sy_bits[0], sy_bits[1]));
        }
        out
    }

    fn glow(&self, content: &Content<'_>) -> Vec<u8> {
        let (light, radius, strength) = (premultiplied(self.arguments[0], WHITE), self.number(1, 6.).clamp(1., 24.), self.number(2, 0.8).clamp(0., 2.));
        if !light.iter().all(|v| v.is_finite()) || !radius.is_finite() || !strength.is_finite() {
            return self.glow_fallback(content, light, radius, strength);
        }
        if strength == 0. {
            return clamped(content.pixels);
        }
        let columns = content.columns;
        let mut opaque_rows = Vec::with_capacity(content.rows);
        let mut all_opaque = true;
        for row in content.pixels.chunks_exact(columns) {
            let opaque = row.iter().all(|pixel| pixel[3] == 255);
            opaque_rows.push(opaque);
            all_opaque &= opaque;
        }
        if all_opaque {
            return content.pixels.as_flattened().to_vec();
        }
        let mut taps = Vec::with_capacity(RINGS * RAYS * 4);
        let mut total = 0.;
        for ring in 1..=RINGS {
            let (reach, weight) = (radius * ring as f32 / RINGS as f32, 1. - (ring - 1) as f32 * 0.3);
            for ray in 0..RAYS {
                let (sin, cos) = ((ray as f32 + ring as f32 * 0.5) * TAU / RAYS as f32).sin_cos();
                let (x, y) = (cos * reach * content.density[0], sin * reach * content.density[1]);
                let (left, top) = (floor(x), floor(y));
                let (across, down) = (x - left, y - top);
                let (left, top) = (left as isize, top as isize);
                for (dx, dy, share) in [(0, 0, (1. - across) * (1. - down)), (1, 0, across * (1. - down)), (0, 1, (1. - across) * down), (1, 1, across * down)] {
                    let share = share * weight;
                    if !share.is_finite() {
                        return self.glow_fallback(content, light, radius, strength);
                    }
                    let (Some(dx), Some(dy)) = (left.checked_add(dx), top.checked_add(dy)) else { continue };
                    if share != 0. && dx.unsigned_abs() < columns && dy.unsigned_abs() < content.rows {
                        taps.push((dx, dy, share));
                    }
                }
                total += weight;
            }
        }
        if taps.is_empty() {
            return clamped(content.pixels);
        }
        taps.sort_unstable_by_key(|&(dx, dy, _)| (dy, dx));
        let mut merged = 0;
        for i in 0..taps.len() {
            let (dx, dy, share) = taps[i];
            if merged > 0 && taps[merged - 1].0 == dx && taps[merged - 1].1 == dy {
                taps[merged - 1].2 += share;
            } else {
                taps[merged] = (dx, dy, share);
                merged += 1;
            }
        }
        taps.truncate(merged);
        taps.retain(|&(_, _, share)| share != 0.);
        if taps.is_empty() {
            return clamped(content.pixels);
        }
        let factor = strength * 1.5 / total;
        let light_scaled = light.map(|v| v * (1. / 255.));
        let groups: Vec<_> = taps.chunk_by(|a, b| a.1 == b.1).collect();
        const UNSEEN: u8 = 0;
        const EMPTY: u8 = 1;
        const READY: u8 = 2;
        let mut row_state = vec![UNSEEN; content.rows];
        let mut row_meta = vec![(0usize, 0usize, 0usize); content.rows];
        let mut alphas = Vec::new();
        let mut near = vec![0.; columns];
        let mut out = vec![0; content.pixels.len() * 4];
        let out_rows = out.as_chunks_mut::<4>().0.chunks_exact_mut(columns);
        for (y, (out_row, row)) in out_rows.zip(content.pixels.chunks_exact(columns)).enumerate() {
            if opaque_rows[y] {
                out_row.copy_from_slice(row);
                continue;
            }
            let (op_lo, op_hi) = opaque_center(row);
            let mut dirty_lo = columns;
            let mut dirty_hi = 0;
            for group in &groups {
                let dy = group[0].1;
                let Some(from) = y.checked_add_signed(dy).filter(|from| *from < content.rows) else { continue };
                let (s_lo, s_hi, offset) = match row_state[from] {
                    READY => row_meta[from],
                    EMPTY => continue,
                    _ => {
                        let src_row = &content.pixels[from * columns..][..columns];
                        let (s_lo, s_hi) = if opaque_rows[from] { (0, columns) } else { row_span(src_row) };
                        if s_lo >= s_hi {
                            row_state[from] = EMPTY;
                            continue;
                        }
                        let offset = alphas.len();
                        alphas.extend(src_row[s_lo..s_hi].iter().map(|pixel| f32::from(pixel[3])));
                        let meta = (s_lo, s_hi, offset);
                        row_meta[from] = meta;
                        row_state[from] = READY;
                        meta
                    }
                };
                let source = &alphas[offset..offset + (s_hi - s_lo)];
                for &(dx, _, share) in *group {
                    let x_lo = (s_lo as isize - dx).max(0) as usize;
                    let x_hi = (s_hi as isize - dx).min(columns as isize).max(0) as usize;
                    if op_lo < op_hi {
                        add_range(&mut near, source, s_lo, dx, share, x_lo, x_hi.min(op_lo), &mut dirty_lo, &mut dirty_hi);
                        add_range(&mut near, source, s_lo, dx, share, x_lo.max(op_hi), x_hi, &mut dirty_lo, &mut dirty_hi);
                    } else {
                        add_range(&mut near, source, s_lo, dx, share, x_lo, x_hi, &mut dirty_lo, &mut dirty_hi);
                    }
                }
            }
            let (own_lo, own_hi) = match row_state[y] {
                READY => (row_meta[y].0, row_meta[y].1),
                EMPTY => (0, 0),
                _ => row_span(row),
            };
            let finish = |out_row: &mut [[u8; 4]], near: &mut [f32], seg_lo: usize, seg_hi: usize| {
                let lo = dirty_lo.max(seg_lo);
                let hi = dirty_hi.min(seg_hi);
                if lo >= hi {
                    let c_lo = own_lo.max(seg_lo);
                    let c_hi = own_hi.min(seg_hi);
                    if c_lo < c_hi {
                        clamp_slice(&mut out_row[c_lo..c_hi], &row[c_lo..c_hi]);
                    }
                    return;
                }
                let left_lo = own_lo.max(seg_lo);
                let left_hi = own_hi.min(lo);
                if left_lo < left_hi {
                    clamp_slice(&mut out_row[left_lo..left_hi], &row[left_lo..left_hi]);
                }
                for (out_pixel, (pixel, sum)) in out_row[lo..hi].iter_mut().zip(row[lo..hi].iter().zip(&mut near[lo..hi])) {
                    let alpha = pixel[3];
                    if *sum == 0. || alpha == 255 {
                        *out_pixel = [pixel[0].min(alpha), pixel[1].min(alpha), pixel[2].min(alpha), alpha];
                    } else {
                        let halo = (*sum * factor).min(255.) * f32::from(255 - alpha);
                        let [r, g, b, a]: [u8; 4] = from_fn(|i| (f32::from(pixel[i]) + light_scaled[i] * halo + 0.5) as u8);
                        *out_pixel = [r.min(a), g.min(a), b.min(a), a];
                    }
                    *sum = 0.;
                }
                let right_lo = own_lo.max(hi);
                let right_hi = own_hi.min(seg_hi);
                if right_lo < right_hi {
                    clamp_slice(&mut out_row[right_lo..right_hi], &row[right_lo..right_hi]);
                }
            };
            if op_lo < op_hi {
                finish(out_row, &mut near, 0, op_lo);
                out_row[op_lo..op_hi].copy_from_slice(&row[op_lo..op_hi]);
                finish(out_row, &mut near, op_hi, columns);
            } else {
                finish(out_row, &mut near, 0, columns);
            }
        }
        out
    }

    fn glow_fallback(&self, content: &Content<'_>, light: Color, radius: f32, strength: f32) -> Vec<u8> {
        let mut taps = Vec::with_capacity(RINGS * RAYS * 4);
        let mut total = 0.;
        for ring in 1..=RINGS {
            let (reach, weight) = (radius * ring as f32 / RINGS as f32, 1. - (ring - 1) as f32 * 0.3);
            for ray in 0..RAYS {
                let (sin, cos) = ((ray as f32 + ring as f32 * 0.5) * TAU / RAYS as f32).sin_cos();
                let (x, y) = (cos * reach * content.density[0], sin * reach * content.density[1]);
                let (left, top) = (floor(x), floor(y));
                let (across, down) = (x - left, y - top);
                for (dx, dy, share) in [(0, 0, (1. - across) * (1. - down)), (1, 0, across * (1. - down)), (0, 1, (1. - across) * down), (1, 1, across * down)] {
                    taps.push((left as isize + dx, top as isize + dy, share * weight));
                }
                total += weight;
            }
        }
        let alphas: Vec<_> = content.pixels.iter().map(|pixel| f32::from(pixel[3])).collect();
        let mut near = vec![0.; content.columns];
        let mut out = Vec::with_capacity(content.pixels.len() * 4);
        for (y, row) in content.pixels.chunks_exact(content.columns).enumerate() {
            near.fill(0.);
            for (dx, dy, share) in &taps {
                let Some(from) = y.checked_add_signed(*dy).filter(|from| *from < content.rows) else { continue };
                let source = &alphas[from * content.columns..][..content.columns];
                let (skip, start) = ((-dx).max(0) as usize, (*dx).max(0) as usize);
                for (sum, alpha) in near.iter_mut().skip(skip).zip(source.iter().skip(start)) {
                    *sum += alpha * share;
                }
            }
            for (pixel, near) in row.iter().zip(&near) {
                let halo = (near / total * strength * 1.5).min(255.) * (1. - f32::from(pixel[3]) / 255.);
                let [r, g, b, a]: [u8; 4] = from_fn(|i| (f32::from(pixel[i]) + light[i] * halo + 0.5) as u8);
                out.extend([r.min(a), g.min(a), b.min(a), a]);
            }
        }
        out
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const RED: [u8; 4] = [200, 0, 0, 255];
    const BLUE: [u8; 4] = [0, 0, 200, 255];
    const EMPTY: [u8; 4] = [0; 4];

    fn arguments(given: &[[f32; 4]]) -> Arguments {
        from_fn(|i| given.get(i).copied().unwrap_or_default())
    }

    fn draw(kind: Kind, time: f32, given: &[[f32; 4]], starts: &[f32], side: usize, pixel: impl Fn(usize, usize) -> [u8; 4]) -> Vec<[u8; 4]> {
        let pixels: Vec<_> = (0..side * side).map(|i| pixel(i % side, i / side)).collect();
        let content = Content { pixels: &pixels, columns: side, rows: side, origin: [0.; 2], density: [1.; 2] };
        let shade = Shade { kind, time, size: [side as f32; 2], arguments: arguments(given), starts, columns: starts.len(), passes: &[] };
        shade.draw(&content).unwrap().as_chunks::<4>().0.to_vec()
    }

    #[test]
    fn color_effects_keep_the_coverage() {
        let half = |_, _| [100, 0, 0, 128];
        assert_eq!(draw(Kind::Grayscale, 0., &[[1., 0., 0., 0.]], &[], 2, half), [[21, 21, 21, 128]; 4]);
        assert_eq!(draw(Kind::Grayscale, 0., &[], &[], 2, half), [[100, 0, 0, 128]; 4]);
        assert_eq!(draw(Kind::Tint, 0., &[[0., 0., 1., 1.]], &[], 2, half), [[0, 0, 128, 128]; 4]);
        assert_eq!(draw(Kind::Tint, 0., &[[0., 0., 1., 1.], [0.5, 0., 0., 0.]], &[], 2, half), [[50, 0, 64, 128]; 4]);
        for pixel in draw(Kind::Noise, 0.3, &[[1., 0., 0., 0.]], &[], 16, half) {
            assert!(pixel[3] == 128 && pixel[..3].iter().all(|v| *v <= 128), "{pixel:?}");
        }
        assert_eq!(draw(Kind::Noise, 0.3, &[], &[], 8, |_, _| EMPTY), [EMPTY; 64]);
    }

    #[test]
    fn a_shimmer_crosses_the_view_and_leaves_it() {
        let bright = |time: f32| {
            let row = draw(Kind::Shimmer, time, &[[0.; 4], [0.2, 0., 0., 0.], [1., 0., 0., 0.]], &[], 40, |_, _| RED);
            (0..40).filter(|x| row[*x][1] > 60).collect::<Vec<_>>()
        };
        let (early, late) = (bright(0.4), bright(0.7));
        assert!(!early.is_empty() && !late.is_empty() && early[0] < late[0], "{early:?} {late:?}");
        assert!(bright(0.).is_empty());
        assert_eq!(bright(0.4), bright(5.4));
    }

    #[test]
    fn a_wave_moves_rows_and_shows_nothing_outside_the_content() {
        let given = [[4., 0., 0., 0.], [1e6, 0., 0., 0.], [1., 0., 0., 0.]];
        let row = |_, y| if y == 10 { RED } else { EMPTY };
        let shown = draw(Kind::Wave, TAU / 4., &given, &[], 20, row);
        assert_eq!((shown[6 * 20 + 5], shown[10 * 20 + 5]), (RED, EMPTY));
        let full = draw(Kind::Wave, TAU / 4., &given, &[], 20, |_, _| RED);
        assert_eq!((full[15 * 20 + 5], full[17 * 20 + 5]), (RED, EMPTY));
    }

    #[test]
    fn wave_columns_match_per_pixel_sampling() {
        let mut rng = 43u32;
        for (columns, rows) in [(1, 1), (1, 2), (3, 5), (8, 8), (12, 17), (63, 2), (64, 3), (65, 2), (1024, 1), (16, 16), (1, 300), (127, 51)] {
            let pixels: Vec<_> = (0..columns * rows).map(|_| {
                rng = rng.wrapping_mul(1664525).wrapping_add(1013904223);
                let [r, g, b, a] = rng.to_le_bytes();
                [r.min(a), g.min(a), b.min(a), a]
            }).collect();
            for density in [[0.75, 1.25], [1., 1.], [2., 2.], [0.03125, 9.25]] {
                for origin in [[0., 0.], [0.3, -1.7], [73.25, -8.5]] {
                    let content = Content { pixels: &pixels, columns, rows, origin, density };
                    for (height, length, speed, time) in [(4., 40., 2., 0.3), (13., 19., 1.5, 0.8), (-4., -40., -2., 1.5), (1e-38, 1e-38, 1e-38, 1e-38), (1e6, 1e6, 1e6, 1e6)] {
                        let given = [[height, 0., 0., 0.], [length, 0., 0., 0.], [speed, 0., 0., 0.]];
                        let shade = Shade { kind: Kind::Wave, time, size: [columns as f32, rows as f32], arguments: arguments(&given), starts: &[], columns: 0, passes: &[] };
                        let expected = content.each(|[x, y], _| content.sample([x, y + (x / length * TAU + time * speed).sin() * height]));
                        assert_eq!(shade.draw(&content).unwrap(), expected);
                    }
                }
            }
        }
    }

    #[test]
    fn a_ripple_starts_at_its_origin_and_repeats() {
        let given = [[5.5, 5.5, 1., 0.], [3., 0., 0., 0.], [15., 0., 0., 0.], [1., 0., 0., 0.], [100., 0., 0., 0.], [1., 0., 0., 0.]];
        let shown = |time: f32| draw(Kind::Ripple, time, &given, &[], 40, |_, _| RED);
        assert_eq!(shown(0.), vec![RED; 1600]);
        let early = shown(0.1);
        assert!(early[5 * 40 + 5][1] > 30);
        assert_eq!(early[5 * 40 + 35], RED);
        assert_eq!(early, shown(1.1).iter().zip(&early).map(|(a, b)| if (0..4).all(|i| a[i].abs_diff(b[i]) <= 1) { *b } else { *a }).collect::<Vec<_>>());
    }

    #[test]
    fn blocks_show_the_content_at_their_centre() {
        let halves = |x, _| if x < 2 { RED } else { BLUE };
        let shown = draw(Kind::Pixellate, 0., &[[4., 0., 0., 0.]], &[], 8, halves);
        assert_eq!(shown[0], [100, 0, 100, 255]);
        assert!(shown.iter().enumerate().all(|(i, pixel)| *pixel == if i % 8 < 4 { shown[0] } else { BLUE }));
    }

    #[test]
    fn pixellate_spans_match_per_pixel_sampling() {
        let mut rng = 43u32;
        for (columns, rows) in [(1, 1), (1, 300), (3, 5), (4, 4), (7, 9), (12, 17), (63, 2), (64, 3), (65, 8), (1024, 1), (16, 16), (127, 51)] {
            let pixels: Vec<_> = (0..columns * rows).map(|_| {
                rng = rng.wrapping_mul(1664525).wrapping_add(1013904223);
                let [r, g, b, a] = rng.to_le_bytes();
                [r.min(a), g.min(a), b.min(a), a]
            }).collect();
            for density in [[0.75, 1.25], [1., 1.], [2., 2.], [0.03125, 9.25], [f32::MIN_POSITIVE, 2.], [f32::MAX, f32::MAX]] {
                for origin in [[0., 0.], [0.3, -1.7], [73.25, -8.5], [f32::MAX, -f32::MAX]] {
                    let content = Content { pixels: &pixels, columns, rows, origin, density };
                    for given in [0., 0.25, 1., 2., 3., 6., 7.25, 64., -7., f32::MIN_POSITIVE, f32::MAX, f32::INFINITY, f32::NAN] {
                        let shade = Shade { kind: Kind::Pixellate, time: 0., size: [columns as f32, rows as f32], arguments: arguments(&[[given, 0., 0., 0.]]), starts: &[], columns: 0, passes: &[] };
                        let cell = shade.number(0, 6.);
                        let expected = content.each(|position, _| content.sample(position.map(|v| (floor(v / cell) + 0.5) * cell)));
                        assert_eq!(shade.draw(&content).unwrap(), expected, "{columns}x{rows}, {origin:?}, {density:?}, {given}");
                    }
                }
            }
        }
    }

    #[test]
    fn pixellate_preserves_following_blur_passes() {
        let (columns, rows) = (32, 24);
        let pixels: Vec<_> = (0..columns * rows).map(|i| {
            let a = (i * 13 + 19) as u8;
            [(i as u8).min(a), ((i * 3) as u8).min(a), ((i * 7) as u8).min(a), a]
        }).collect();
        let content = Content { pixels: &pixels, columns, rows, origin: [0.3, -1.7], density: [1., 2.] };
        let size = [32., 12.];
        let reference = content.each(|position, _| content.sample(position.map(|v| (floor(v / 6.) + 0.5) * 6.)));
        for given in [&[1.2, 0.8, 0., 0., 0., 0., 0.][..], &[2., 1., 3., 0., 0., 0., 0., 1., 2., 4., 1., 1., 20., 8.][..]] {
            let shade = Shade { kind: Kind::Pixellate, time: 0., size, arguments: arguments(&[[6., 0., 0., 0.]]), starts: &[], columns: 0, passes: given };
            let expected = passes::draw(reference.as_chunks().0, columns, content.origin, content.density, size, &passes::read(given));
            assert_eq!(shade.draw(&content).unwrap(), expected);
        }
    }

    #[test]
    fn a_mosaic_reveals_each_cell_from_its_own_start() {
        let given = [[2., 1., 0., 0.], [1., 0., 0., 0.]];
        let stripes = |x, _| if x % 4 < 2 { RED } else { BLUE };
        let shown = |time: f32| draw(Kind::Mosaic, time, &given, &[0., 5.], 16, stripes);
        let first = shown(0.5);
        assert!(first[..4].iter().all(|pixel| *pixel == first[0]) && first[0] != RED);
        assert_eq!(first[8..16], [EMPTY; 8]);
        let sharp = shown(2.);
        assert_eq!((sharp[0], sharp[2], sharp[12]), (RED, BLUE, EMPTY));
        assert_eq!(shown(7.)[8..12], [RED, RED, BLUE, BLUE]);
    }

    #[test]
    fn mosaic_spans_match_per_pixel_sampling() {
        fn reference(shade: &Shade<'_>, content: &Content<'_>) -> Vec<u8> {
            let grid: [f32; 2] = from_fn(|i| shade.arguments[0][i].floor().max(1.));
            let (step, coarse, fine) = (shade.number(1, 0.08), positive(shade.arguments[2][0], 2.), positive(shade.arguments[2][1], 4.));
            let cell: [f32; 2] = from_fn(|i| shade.size[i] / grid[i]);
            let rows = shade.starts.len().checked_div(shade.columns).unwrap_or(0);
            content.each(|position, color| {
                let index: [f32; 2] = from_fn(|i| floor(position[i] / cell[i]).max(0.).min(grid[i] - 1.));
                let start = if rows > 0 {
                    let at = |i: usize, count: usize| (((index[i] + 0.5) / grid[i] * count as f32) as usize).min(count - 1);
                    shade.starts[at(1, rows) * shade.columns + at(0, shade.columns)]
                } else {
                    0.
                };
                let stage = (shade.time - start) / step;
                if stage < 0. {
                    return CLEAR;
                }
                if stage >= 2. {
                    return color;
                }
                let parts = if stage < 1. { coarse } else { fine };
                content.sample(from_fn(|i| {
                    let block = cell[i] / parts;
                    let shift = shade.arguments[3][i] * block;
                    (floor((position[i] - shift) / block) + 0.5) * block + shift
                }))
            })
        }
        let mut rng = 91u32;
        let starts_table = [0., 0.1, 0.25, 0.4, 0.15, 0.05, 0.3, 0.5, 0.2];
        for (columns, rows) in [(1, 1), (3, 5), (16, 16), (32, 24), (64, 48), (127, 51)] {
            let pixels: Vec<_> = (0..columns * rows).map(|_| {
                rng = rng.wrapping_mul(1664525).wrapping_add(1013904223);
                rng.to_le_bytes()
            }).collect();
            for density in [[1., 1.], [2., 2.], [0.75, 1.5]] {
                let origin = [0.3, -1.7];
                let content = Content { pixels: &pixels, columns, rows, origin, density };
                let size = [columns as f32 / density[0], rows as f32 / density[1]];
                for &(starts, start_cols) in &[(&[][..], 0), (&starts_table[..], 3), (&[0.2][..], 0)] {
                    for time in [-1., 0., 0.05, 0.2, 0.35, 0.5, 1.2, f32::NAN, f32::INFINITY] {
                        for given in [
                            [[4., 3., 0., 0.], [0.15, 0., 0., 0.], [2., 4., 0., 0.], [0.25, -0.5, 0., 0.]],
                            [[1., 1., 0., 0.], [0.2, 0., 0., 0.], [3., 5., 0., 0.], [0., 0., 0., 0.]],
                            [[f32::INFINITY, 2., 0., 0.], [0.1, 0., 0., 0.], [2., 4., 0., 0.], [0., 0., 0., 0.]],
                            [[2., 2., 0., 0.], [0., 0., 0., 0.], [f32::NAN, f32::INFINITY, 0., 0.], [f32::NAN, 0., 0., 0.]],
                        ] {
                            let shade = Shade { kind: Kind::Mosaic, time, size, arguments: arguments(&given), starts, columns: start_cols, passes: &[] };
                            assert_eq!(shade.draw(&content).unwrap(), reference(&shade, &content), "{columns}x{rows} {density:?} {time} {start_cols}");
                        }
                    }
                }
            }
        }
    }

    #[test]
    fn mosaic_preserves_following_blur_passes() {
        let (columns, rows) = (32, 24);
        let pixels: Vec<_> = (0..columns * rows).map(|i| {
            let a = (i * 13 + 19) as u8;
            [(i as u8).min(a), ((i * 3) as u8).min(a), ((i * 7) as u8).min(a), a]
        }).collect();
        let content = Content { pixels: &pixels, columns, rows, origin: [0.3, -1.7], density: [1., 2.] };
        let size = [32., 12.];
        let starts = [0., 0.2, 0.4, 0.1];
        let given_args = [[2., 2., 0., 0.], [0.2, 0., 0., 0.], [2., 4., 0., 0.], [0.25, 0.5, 0., 0.]];
        let blur = &[1.2, 0.8, 0., 0., 0., 0., 0.][..];
        let plain = Shade { kind: Kind::Mosaic, time: 0.35, size, arguments: arguments(&given_args), starts: &starts, columns: 2, passes: &[] };
        let shaded = plain.draw(&content).unwrap();
        let expected = passes::draw(shaded.as_chunks().0, columns, content.origin, content.density, size, &passes::read(blur));
        let with_pass = Shade { passes: blur, ..plain };
        assert_eq!(with_pass.draw(&content).unwrap(), expected);
    }

    #[test]
    fn a_glow_surrounds_the_content() {
        let square = |x: usize, y: usize| if (12..20).contains(&x) && (12..20).contains(&y) { BLUE } else { EMPTY };
        let shown = draw(Kind::Glow, 0., &[[1., 0., 0., 1.], [6., 0., 0., 0.], [1., 0., 0., 0.]], &[], 32, square);
        assert_eq!((shown[16 * 32 + 16], shown[0]), (BLUE, EMPTY));
        let (near, far) = (shown[16 * 32 + 10], shown[16 * 32 + 7]);
        assert!(near[3] > far[3] && far[3] > 0 && near[0] == near[3] && near[2] == 0, "{near:?} {far:?}");
    }

    #[test]
    fn glow_coalesced_and_sparse_matches_reference() {
        let mut rng = 1337u32;
        for (columns, rows) in [(1, 1), (3, 5), (16, 16), (64, 48), (127, 51)] {
            let icon: Vec<_> = (0..columns * rows).map(|i| {
                let (x, y) = (i % columns, i / columns);
                if x * 4 >= columns && x * 4 < columns * 3 && y * 4 >= rows && y * 4 < rows * 3 {
                    BLUE
                } else {
                    EMPTY
                }
            }).collect();
            let corner: Vec<_> = (0..columns * rows).map(|i| if i == 0 { [200, 100, 50, 200] } else { EMPTY }).collect();
            let empty = vec![EMPTY; columns * rows];
            let opaque = vec![RED; columns * rows];
            let rounded: Vec<_> = (0..columns * rows).map(|i| {
                let (x, y) = (i % columns, i / columns);
                let r = columns.min(rows) / 4;
                let dx = if x < r { r - x } else if x >= columns - r { x + 1 - (columns - r) } else { 0 };
                let dy = if y < r { r - y } else if y >= rows - r { y + 1 - (rows - r) } else { 0 };
                if dx * dx + dy * dy <= r * r { [40, 80, 160, 255] } else { [255, 0, 255, 0] }
            }).collect();
            let holes: Vec<_> = (0..columns * rows).map(|i| {
                let (x, y) = (i % columns, i / columns);
                if (x == 0 || x + 1 == columns || (x == columns / 2 && y % 3 == 0)) && y % 2 == 0 {
                    [100, 100, 100, 128]
                } else {
                    RED
                }
            }).collect();
            let noise: Vec<_> = (0..columns * rows).map(|_| {
                rng = rng.wrapping_mul(1664525).wrapping_add(1013904223);
                let [r, g, b, a] = rng.to_le_bytes();
                [r.min(a), g.min(a), b.min(a), a]
            }).collect();
            for (name, pixels) in [("empty", &empty), ("opaque", &opaque), ("icon", &icon), ("corner", &corner), ("rounded", &rounded), ("holes", &holes), ("noise", &noise)] {
                for density in [[1., 1.], [2., 2.], [0.75, 1.5]] {
                    let content = Content { pixels, columns, rows, origin: [0.; 2], density };
                    for radius in [1., 3., 6., 18., 24.] {
                        for strength in [0., 0.8, 2.] {
                            let given = [[0.9, 0.4, 0.2, 1.], [radius, 0., 0., 0.], [strength, 0., 0., 0.]];
                            let shade = Shade { kind: Kind::Glow, time: 0., size: [columns as f32, rows as f32], arguments: arguments(&given), starts: &[], columns: 0, passes: &[] };
                            let light = premultiplied(shade.arguments[0], WHITE);
                            let expected = shade.glow_fallback(&content, light, shade.number(1, 6.).clamp(1., 24.), shade.number(2, 0.8).clamp(0., 2.));
                            let actual = shade.draw(&content).unwrap();
                            assert_eq!(actual.len(), expected.len());
                            for (idx, (a, e)) in actual.as_chunks::<4>().0.iter().zip(expected.as_chunks::<4>().0).enumerate() {
                                if name == "empty" || name == "opaque" || pixels[idx][3] == 255 {
                                    assert_eq!(a, e, "{name} {columns}x{rows} {density:?} r={radius} s={strength} px={idx}");
                                } else {
                                    assert!((0..4).all(|c| a[c].abs_diff(e[c]) <= 1), "{name} {columns}x{rows} {density:?} r={radius} s={strength} px={idx} {a:?} != {e:?}");
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    #[test]
    fn glow_preserves_following_blur_passes() {
        let (columns, rows) = (32, 24);
        let pixels: Vec<_> = (0..columns * rows).map(|i| {
            let (x, y) = (i % columns, i / columns);
            if (10..22).contains(&x) && (7..17).contains(&y) { BLUE } else { EMPTY }
        }).collect();
        let content = Content { pixels: &pixels, columns, rows, origin: [0., 0.], density: [1., 1.] };
        let size = [32., 24.];
        let given = [[1., 0.5, 0., 1.], [6., 0., 0., 0.], [1., 0., 0., 0.]];
        let blur = &[1.5, 0.9, 0., 0., 0., 0., 0.][..];
        let plain = Shade { kind: Kind::Glow, time: 0., size, arguments: arguments(&given), starts: &[], columns: 0, passes: &[] };
        let light = premultiplied(plain.arguments[0], WHITE);
        let reference = plain.glow_fallback(&content, light, 6., 1.);
        let expected = passes::draw(reference.as_chunks().0, columns, content.origin, content.density, size, &passes::read(blur));
        let with_pass = Shade { passes: blur, ..plain };
        let actual = with_pass.draw(&content).unwrap();
        assert!(actual.iter().zip(&expected).all(|(a, e)| a.abs_diff(*e) <= 1));
    }

    #[test]
    fn hostile_arguments_are_drawn() {
        for value in [-1e6, -1., 1e-38, 1e6] {
            for index in 0..10 {
                let shown = draw(Kind::new(index).unwrap(), value, &[[value; 4]; 8], &[value], 8, |_, _| RED);
                assert!(shown.iter().all(|[r, g, b, a]| r.max(g).max(b) <= a), "{index} {value}");
            }
        }
        assert!(Kind::new(11).is_none());
    }

    #[test]
    fn unusable_content_is_refused() {
        let pixels = [RED; 4];
        let shade = Shade { kind: Kind::Tint, time: 0., size: [2.; 2], arguments: arguments(&[]), starts: &[], columns: 0, passes: &[] };
        let content = |columns, density: f32, origin: f32| Content { pixels: &pixels, columns, rows: 2, origin: [origin; 2], density: [density; 2] };
        assert!(shade.draw(&content(2, 1., 0.)).is_some());
        for (columns, density, origin) in [(0, 1., 0.), (3, 1., 0.), (2, 0., 0.), (2, f32::NAN, 0.), (2, 1., f32::INFINITY)] {
            assert!(shade.draw(&content(columns, density, origin)).is_none());
        }
    }
}
