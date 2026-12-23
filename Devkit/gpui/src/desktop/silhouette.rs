use super::{
    shade::Content,
    shader::{Arguments, positive},
};
use std::array::from_fn;

const FINEST: f32 = 32.;
const TAILS: f32 = 3.;

pub fn finest(arguments: &Arguments) -> f32 {
    let [radius, sigma, ..] = arguments[0];
    FINEST / radius.abs().max(sigma).max(f32::MIN_POSITIVE)
}

fn spread(content: &Content<'_>, radius: f32, shrink: bool) -> Vec<Vec<u8>> {
    let (columns, rows) = (content.columns, content.pixels.len() / content.columns);
    let margin = radius.ceil() as usize;
    let mut reaches = Vec::new();
    let mut planes = Vec::new();
    for reach in radius as usize..=margin {
        let mut plane = vec![if shrink { 255 } else { 0 }; content.pixels.len()];
        let border = if shrink { reach } else { 0 };
        let active = columns > 2 * border && rows > 2 * border;
        if active && shrink {
            for row in plane
                .chunks_exact_mut(columns)
                .skip(border)
                .take(rows - 2 * border)
            {
                row[border..columns - border].fill(0);
            }
        }
        reaches.push((reach, border, active));
        planes.push(plane);
    }
    if reaches.iter().all(|&(_, _, active)| !active) {
        return planes;
    }

    let inf = (margin + 1) as u32;
    let mut g = vec![inf; content.pixels.len()];
    let mut any_full = false;
    let mut any_partial = false;
    for y in 0..rows {
        let row_start = y * columns;
        let pixels = &content.pixels[row_start..row_start + columns];
        if y == 0 {
            let g_row = &mut g[..columns];
            for (dst, pixel) in g_row.iter_mut().zip(pixels) {
                let v = if shrink { 255 - pixel[3] } else { pixel[3] };
                if v == 255 {
                    *dst = 0;
                    any_full = true;
                } else if v != 0 {
                    any_partial = true;
                }
            }
        } else {
            let (prev_slice, cur_slice) = g.split_at_mut(row_start);
            let prev = &prev_slice[row_start - columns..row_start];
            let g_row = &mut cur_slice[..columns];
            for ((dst, &up), pixel) in g_row.iter_mut().zip(prev).zip(pixels) {
                let v = if shrink { 255 - pixel[3] } else { pixel[3] };
                if v == 255 {
                    *dst = 0;
                    any_full = true;
                } else {
                    if v != 0 {
                        any_partial = true;
                    }
                    *dst = (up + 1).min(inf);
                }
            }
        }
    }

    if any_full {
        for y in (0..rows - 1).rev() {
            let row_start = y * columns;
            let (cur_slice, next_slice) = g.split_at_mut(row_start + columns);
            let g_row = &mut cur_slice[row_start..row_start + columns];
            let next = &next_slice[..columns];
            for (dst, &down) in g_row.iter_mut().zip(next) {
                let cand = down + 1;
                if cand < *dst {
                    *dst = cand;
                }
            }
        }

        let min_border = reaches
            .iter()
            .filter(|&&(_, _, active)| active)
            .map(|&(_, border, _)| border)
            .min()
            .unwrap_or(0);
        let mut v_idx = vec![0i64; columns];
        let mut z_bound = vec![0i64; columns + 1];
        let margin_u32 = margin as u32;
        for y in min_border..rows - min_border {
            let g_row = &g[y * columns..(y + 1) * columns];
            let mut count = 0usize;
            for (q, &gv) in g_row.iter().enumerate() {
                if gv > margin_u32 {
                    continue;
                }
                let q_i = q as i64;
                let gq2 = i64::from(gv) * i64::from(gv);
                while count > 0 {
                    let i_i = v_idx[count - 1];
                    let gi = i64::from(g_row[i_i as usize]);
                    let num = (q_i * q_i + gq2) - (i_i * i_i + gi * gi);
                    let den = 2 * (q_i - i_i);
                    let first_x = (num + den - 1).div_euclid(den);
                    if first_x <= z_bound[count - 1] {
                        count -= 1;
                    } else {
                        z_bound[count] = first_x;
                        break;
                    }
                }
                if count == 0 {
                    z_bound[0] = i64::MIN;
                }
                v_idx[count] = q_i;
                count += 1;
            }
            if count == 0 {
                continue;
            }
            z_bound[count] = i64::MAX;
            for (plane, &(reach, border, active)) in planes.iter_mut().zip(&reaches) {
                if !active || y < border || y >= rows - border {
                    continue;
                }
                let thresh = (reach * (reach + 1)) as i64;
                let mut k = 0usize;
                let start_x = border as i64;
                while z_bound[k + 1] <= start_x {
                    k += 1;
                }
                let out_row = &mut plane[y * columns..(y + 1) * columns];
                for x in border..columns - border {
                    let x_i = x as i64;
                    while z_bound[k + 1] <= x_i {
                        k += 1;
                    }
                    let src_x = v_idx[k];
                    let dx = x_i - src_x;
                    let dy = i64::from(g_row[src_x as usize]);
                    if dx * dx + dy * dy <= thresh {
                        out_row[x] = 255;
                    }
                }
            }
        }
    }

    if !any_partial {
        return planes;
    }

    let width = columns + 2 * margin;
    let mut levels = vec![Vec::new(); (2 * margin + 1).ilog2() as usize + 1];
    for (index, &(reach, border, active)) in reaches.iter().enumerate() {
        if active {
            for down in 0..=reach {
                let half = (reach * (reach + 1) - down * down).isqrt();
                levels[(2 * half + 1).ilog2() as usize].push((index, border, down, half));
            }
        }
    }
    let mut row = vec![0u8; width];
    let mut next = vec![0u8; width];
    for (y, pixels) in content.pixels.chunks_exact(columns).enumerate() {
        let mut first = columns;
        let mut end = 0usize;
        let middle = &mut row[margin..margin + columns];
        for (x, (v, pixel)) in middle.iter_mut().zip(pixels).enumerate() {
            let raw = if shrink { 255 - pixel[3] } else { pixel[3] };
            let part = if raw == 255 { 0 } else { raw };
            *v = part;
            if part != 0 {
                if first == columns {
                    first = x;
                }
                end = x + 1;
            }
        }
        if first == columns {
            continue;
        }
        row[..margin].fill(0);
        row[margin + columns..].fill(0);
        for (level, offsets) in levels.iter().enumerate() {
            let span = 1 << level;
            if level > 0 {
                let shift = span / 2;
                for ((v, a), b) in next.iter_mut().zip(&row).zip(&row[shift..]) {
                    *v = (*a).max(*b);
                }
                next[width - shift..].copy_from_slice(&row[width - shift..]);
                std::mem::swap(&mut row, &mut next);
            }
            for &(index, border, down, half) in offsets {
                let lo = first.saturating_sub(half).max(border);
                let hi = (end + half).min(columns - border);
                if lo >= hi {
                    continue;
                }
                let left = &row[margin + lo - half..];
                let right = &row[margin + lo + half + 1 - span..];
                let mut scatter = |to: usize| {
                    if (border..rows - border).contains(&to) {
                        let start = to * columns;
                        let out = &mut planes[index][start + lo..start + hi];
                        for ((out, a), b) in out.iter_mut().zip(left).zip(right) {
                            *out = (*out).max(*a).max(*b);
                        }
                    }
                };
                scatter(y + down);
                if down > 0 && down <= y {
                    scatter(y - down);
                }
            }
        }
    }
    planes
}

fn add(sums: &mut [f32], row: &[f32], share: f32) {
    for (sum, v) in sums.iter_mut().zip(row) {
        *sum += v * share;
    }
}

fn add4(
    sums: &mut [f32],
    r0: &[f32],
    w0: f32,
    r1: &[f32],
    w1: f32,
    r2: &[f32],
    w2: f32,
    r3: &[f32],
    w3: f32,
) {
    for ((((sum, &v0), &v1), &v2), &v3) in sums.iter_mut().zip(r0).zip(r1).zip(r2).zip(r3) {
        *sum += v0 * w0 + v1 * w1 + v2 * w2 + v3 * w3;
    }
}

fn soften(
    plane: &mut [f32],
    columns: usize,
    sigma: f32,
    out: &mut [[u8; 4]],
    color: impl Fn(f32) -> [u8; 4],
) {
    let reach = (TAILS * sigma).ceil() as usize;
    let mut weights: Vec<_> = (0..=2 * reach)
        .map(|i| (-0.5 * ((i as f32 - reach as f32) / sigma).powi(2)).exp())
        .collect();
    let inv_total = 1. / weights.iter().sum::<f32>();
    for weight in &mut weights {
        *weight *= inv_total;
    }
    let w_center = weights[reach];
    let half_weights = &weights[reach + 1..];
    let mut padded = vec![0.0f32; columns + 2 * reach];
    let mut bounds = Vec::with_capacity(plane.len() / columns);
    for row in plane.chunks_exact_mut(columns) {
        let Some(first) = row.iter().position(|&v| v != 0.) else {
            bounds.push(0..0);
            continue;
        };
        let end = row.iter().rposition(|&v| v != 0.).unwrap() + 1;
        let range = first.saturating_sub(reach)..(end + reach).min(columns);
        padded[reach + first..reach + end].copy_from_slice(&row[first..end]);
        for (x, dst) in (range.start..range.end).zip(&mut row[range.clone()]) {
            let center = x + reach;
            let mut sum = w_center * padded[center];
            let mut d = 0usize;
            while d + 4 <= half_weights.len() {
                let k0 = d + 1;
                let k1 = d + 2;
                let k2 = d + 3;
                let k3 = d + 4;
                sum += half_weights[d] * (padded[center - k0] + padded[center + k0])
                    + half_weights[d + 1] * (padded[center - k1] + padded[center + k1])
                    + half_weights[d + 2] * (padded[center - k2] + padded[center + k2])
                    + half_weights[d + 3] * (padded[center - k3] + padded[center + k3]);
                d += 4;
            }
            while d < half_weights.len() {
                let k = d + 1;
                sum += half_weights[d] * (padded[center - k] + padded[center + k]);
                d += 1;
            }
            *dst = sum;
        }
        padded[reach + first..reach + end].fill(0.0);
        bounds.push(range);
    }

    let zero_color = color(0.0);
    let mut sums = vec![0.0f32; columns];
    let mut active_rows: Vec<(usize, usize, usize, f32)> = Vec::with_capacity(2 * reach + 1);
    for (y, pixels) in out.chunks_exact_mut(columns).enumerate() {
        let start = y.saturating_sub(reach);
        let end = (y + reach + 1).min(bounds.len());
        active_rows.clear();
        let mut min_lo = columns;
        let mut max_hi = 0usize;
        for (from, range) in (start..end).zip(&bounds[start..end]) {
            if !range.is_empty() {
                min_lo = min_lo.min(range.start);
                max_hi = max_hi.max(range.end);
                active_rows.push((from, range.start, range.end, weights[from + reach - y]));
            }
        }
        if active_rows.is_empty() {
            pixels.fill(zero_color);
            continue;
        }
        pixels[..min_lo].fill(zero_color);
        pixels[max_hi..].fill(zero_color);
        sums[min_lo..max_hi].fill(0.0);
        let mut idx = 0usize;
        while idx + 4 <= active_rows.len() {
            let (f0, l0, h0, w0) = active_rows[idx];
            let (f1, l1, h1, w1) = active_rows[idx + 1];
            let (f2, l2, h2, w2) = active_rows[idx + 2];
            let (f3, l3, h3, w3) = active_rows[idx + 3];
            let lo = l0.min(l1).min(l2).min(l3);
            let hi = h0.max(h1).max(h2).max(h3);
            add4(
                &mut sums[lo..hi],
                &plane[f0 * columns + lo..f0 * columns + hi],
                w0,
                &plane[f1 * columns + lo..f1 * columns + hi],
                w1,
                &plane[f2 * columns + lo..f2 * columns + hi],
                w2,
                &plane[f3 * columns + lo..f3 * columns + hi],
                w3,
            );
            idx += 4;
        }
        while idx < active_rows.len() {
            let (from, lo, hi, share) = active_rows[idx];
            add(
                &mut sums[lo..hi],
                &plane[from * columns + lo..from * columns + hi],
                share,
            );
            idx += 1;
        }
        for (pixel, &alpha) in pixels[min_lo..max_hi].iter_mut().zip(&sums[min_lo..max_hi]) {
            *pixel = color(alpha);
        }
    }
}

pub fn draw(content: &Content<'_>, arguments: &Arguments) -> Vec<u8> {
    let density = (content.density[0] * content.density[1]).sqrt();
    let [radius, sigma, gain, bias] = arguments[0];
    let shrink = radius < 0.;
    let [radius, sigma] = [radius.abs(), sigma].map(|v| (v * density).clamp(0., 2. * FINEST));
    let ([r, g, b, a], inverted, gain) = (arguments[1], arguments[2][0] > 0., positive(gain, 1.));
    let color = |alpha: f32| {
        let cover = (alpha / 255. * gain + bias).clamp(0., 1.);
        let cover = a * if inverted { 1. - cover } else { cover };
        let [r, g, b, a]: [u8; 4] = from_fn(|i| ([r, g, b, 1.][i] * cover * 255. + 0.5) as u8);
        [r.min(a), g.min(a), b.min(a), a]
    };
    let part = radius.fract();
    let blur = sigma > 0.01;
    let mut out = vec![0; content.pixels.len() * 4];
    let pixels = out.as_chunks_mut::<4>().0;
    let planes = if radius <= 0. {
        Vec::new()
    } else {
        spread(content, radius, shrink)
    };
    let alpha = |v: u8| if shrink { 255 - v } else { v };
    if !blur && part == 0. {
        let table: [_; 256] = from_fn(|i| color(i as f32));
        if let Some(plane) = planes.first() {
            for (pixel, &v) in pixels.iter_mut().zip(plane) {
                *pixel = table[alpha(v) as usize];
            }
        } else {
            for (pixel, source) in pixels.iter_mut().zip(content.pixels) {
                *pixel = table[source[3] as usize];
            }
        }
        return out;
    }
    let mut plane: Vec<f32> = if planes.is_empty() {
        content
            .pixels
            .iter()
            .map(|pixel| f32::from(pixel[3]))
            .collect()
    } else if part == 0. {
        planes[0].iter().map(|&v| f32::from(alpha(v))).collect()
    } else {
        let mixed = planes[0]
            .iter()
            .zip(planes.last().unwrap())
            .map(|(&near, &far)| {
                let v = f32::from(near) * (1. - part) + f32::from(far) * part;
                if shrink { 255. - v } else { v }
            });
        if !blur {
            for (pixel, v) in pixels.iter_mut().zip(mixed) {
                *pixel = color(v);
            }
            return out;
        }
        mixed.collect()
    };
    drop(planes);
    soften(&mut plane, content.columns, sigma, pixels, color);
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    const SIDE: usize = 41;
    const WHITE: [f32; 4] = [1.; 4];

    fn alphas(look: [f32; 4], tint: [f32; 4], invert: f32, inside: impl Fn(usize, usize) -> bool) -> Vec<[u8; 4]> {
        let pixels: Vec<_> = (0..SIDE * SIDE).map(|i| if inside(i % SIDE, i / SIDE) { [0, 90, 0, 255] } else { [0; 4] }).collect();
        let content = Content { pixels: &pixels, columns: SIDE, rows: SIDE, origin: [0.; 2], density: [2.; 2] };
        let mut arguments = [[0.; 4]; 8];
        arguments[..3].copy_from_slice(&[look, tint, [invert, 0., 0., 0.]]);
        draw(&content, &arguments).as_chunks::<4>().0.to_vec()
    }

    fn square(x: usize, y: usize) -> bool {
        (15..26).contains(&x) && (15..26).contains(&y)
    }

    fn area(shown: &[[u8; 4]]) -> f32 {
        shown.iter().map(|pixel| f32::from(pixel[3]) / 255.).sum()
    }

    #[test]
    fn a_radius_grows_and_shrinks_the_outline() {
        let at = |shown: &[[u8; 4]], x: usize, y: usize| shown[y * SIDE + x][3];
        let grown = alphas([4., 0., 0., 0.], WHITE, 0., square);
        assert_eq!([6, 7, 33, 34].map(|x| at(&grown, x, 20)), [0, 255, 255, 0]);
        assert_eq!((at(&grown, 9, 9), at(&grown, 8, 8)), (255, 0));
        let half = alphas([0.25, 0., 0., 0.], WHITE, 0., square);
        assert_eq!([13, 14, 15].map(|x| at(&half, x, 20)), [0, 128, 255]);
        let shrunk = alphas([-2., 0., 0., 0.], WHITE, 0., square);
        assert_eq!([18, 19, 21, 22].map(|x| at(&shrunk, x, 20)), [0, 255, 255, 0]);
        assert_eq!(area(&alphas([-3., 0., 0., 0.], WHITE, 0., square)), 0.);
        let full = alphas([-1., 0., 0., 0.], WHITE, 0., |_, _| true);
        assert_eq!([1, 2, 38, 39].map(|x| at(&full, x, 20)), [0, 255, 255, 0]);
    }

    #[test]
    fn a_large_disc_is_round() {
        let shown = alphas([8., 0., 0., 0.], WHITE, 0., |x, y| (x, y) == (20, 20));
        let wanted = std::f32::consts::PI * 16.5 * 16.5;
        assert!((area(&shown) - wanted).abs() < 0.03 * wanted, "{} {wanted}", area(&shown));
    }

    #[test]
    fn a_blur_keeps_the_area_and_a_threshold_restores_the_edge() {
        let soft = alphas([0., 1., 0., 0.], WHITE, 0., square);
        assert!((area(&soft) - 121.).abs() < 1., "{}", area(&soft));
        assert!((90..165).contains(&soft[20 * SIDE + 15][3]));
        let cut = alphas([0., 1., 255., 0.5 - 0.5 * 255.], WHITE, 0., square);
        assert!(cut[20 * SIDE + 15][3] == 255 && cut[20 * SIDE + 14][3] == 0 && cut[15 * SIDE + 15][3] == 0);
    }

    #[test]
    fn the_silhouette_takes_one_color_and_can_be_inverted() {
        let tint = [1., 0.5, 0., 0.5];
        let shown = alphas([0.; 4], tint, 0., square);
        assert_eq!((shown[20 * SIDE + 20], shown[0]), ([128, 64, 0, 128], [0; 4]));
        let inverted = alphas([0.; 4], tint, 1., square);
        assert_eq!((inverted[20 * SIDE + 20], inverted[0]), ([0; 4], [128, 64, 0, 128]));
    }

    #[test]
    fn a_large_radius_lowers_the_resolution() {
        let look = |radius: f32, sigma: f32| finest(&[[radius, sigma, 0., 0.], [0.; 4], [0.; 4], [0.; 4], [0.; 4], [0.; 4], [0.; 4], [0.; 4]]);
        assert_eq!((look(-64., 8.), look(2., 64.)), (0.5, 0.5));
        assert!(look(0., 0.) > 1e6);
    }

    fn spread_reference(content: &Content<'_>, radius: f32, shrink: bool) -> Vec<Vec<u8>> {
        let (columns, rows) = (content.columns, content.pixels.len() / content.columns);
        let margin = radius.ceil() as usize;
        let width = columns + 2 * margin;
        let mut levels = vec![Vec::new(); (2 * margin + 1).ilog2() as usize + 1];
        let mut planes = Vec::new();
        for reach in radius as usize..=margin {
            let mut plane = vec![if shrink { 255 } else { 0 }; content.pixels.len()];
            let border = if shrink { reach } else { 0 };
            if columns > 2 * border && rows > 2 * border {
                if shrink {
                    for row in plane
                        .chunks_exact_mut(columns)
                        .skip(border)
                        .take(rows - 2 * border)
                    {
                        row[border..columns - border].fill(0);
                    }
                }
                for down in 0..=reach {
                    let half = (reach * (reach + 1) - down * down).isqrt();
                    levels[(2 * half + 1).ilog2() as usize].push((planes.len(), border, down, half));
                }
            }
            planes.push(plane);
        }
        if levels.iter().all(Vec::is_empty) {
            return planes;
        }
        let mut row = vec![0; width];
        let mut next = vec![0; width];
        for (y, pixels) in content.pixels.chunks_exact(columns).enumerate() {
            row[..margin].fill(0);
            row[margin + columns..].fill(0);
            let middle = &mut row[margin..margin + columns];
            for (v, pixel) in middle.iter_mut().zip(pixels) {
                *v = if shrink { 255 - pixel[3] } else { pixel[3] };
            }
            if middle.iter().all(|&v| v == 0) {
                continue;
            }
            for (level, offsets) in levels.iter().enumerate() {
                let span = 1 << level;
                if level > 0 {
                    for ((v, a), b) in next.iter_mut().zip(&row).zip(&row[span / 2..]) {
                        *v = (*a).max(*b);
                    }
                    std::mem::swap(&mut row, &mut next);
                }
                for &(index, border, down, half) in offsets {
                    let left = &row[margin + border - half..];
                    let right = &row[margin + border + half + 1 - span..];
                    let mut scatter = |to: usize| {
                        if (border..rows - border).contains(&to) {
                            let start = to * columns;
                            let out = &mut planes[index][start + border..start + columns - border];
                            for ((out, a), b) in out.iter_mut().zip(left).zip(right) {
                                *out = (*out).max(*a).max(*b);
                            }
                        }
                    };
                    scatter(y + down);
                    if down > 0 && down <= y {
                        scatter(y - down);
                    }
                }
            }
        }
        planes
    }

    fn soften_reference(
        plane: &mut [f32],
        columns: usize,
        sigma: f32,
        out: &mut [[u8; 4]],
        color: impl Fn(f32) -> [u8; 4],
    ) {
        let reach = (TAILS * sigma).ceil() as usize;
        let mut weights: Vec<_> = (0..=2 * reach)
            .map(|i| (-0.5 * ((i as f32 - reach as f32) / sigma).powi(2)).exp())
            .collect();
        let inv_total = 1. / weights.iter().sum::<f32>();
        for weight in &mut weights {
            *weight *= inv_total;
        }
        let mut sums = vec![0.; columns];
        let mut bounds = Vec::with_capacity(plane.len() / columns);
        for row in plane.chunks_exact_mut(columns) {
            let Some(first) = row.iter().position(|&v| v != 0.) else {
                bounds.push(0..0);
                continue;
            };
            let end = row.iter().rposition(|&v| v != 0.).unwrap() + 1;
            let range = first.saturating_sub(reach)..(end + reach).min(columns);
            sums[range.clone()].fill(0.);
            for (i, &share) in weights.iter().enumerate() {
                let start = first.max(i.saturating_sub(reach));
                let skip = start + reach - i;
                if start < end && skip < columns {
                    add(&mut sums[skip..], &row[start..end], share);
                }
            }
            row[range.clone()].copy_from_slice(&sums[range.clone()]);
            bounds.push(range);
        }
        for (y, pixels) in out.chunks_exact_mut(columns).enumerate() {
            sums.fill(0.);
            let start = y.saturating_sub(reach);
            let end = (y + reach + 1).min(bounds.len());
            for (from, range) in (start..end).zip(&bounds[start..end]) {
                if !range.is_empty() {
                    let row = &plane[from * columns..];
                    add(
                        &mut sums[range.clone()],
                        &row[range.clone()],
                        weights[from + reach - y],
                    );
                }
            }
            for (pixel, &alpha) in pixels.iter_mut().zip(&sums) {
                *pixel = color(alpha);
            }
        }
    }

    #[test]
    fn spread_matches_reference_bit_for_bit() {
        let mut state = 0x9e37_79b9u32;
        let mut next = || {
            state = state.wrapping_mul(1664525).wrapping_add(1013904223);
            (state >> 24) as u8
        };
        for &(cols, rows) in &[(1usize, 1usize), (7, 5), (17, 13), (63, 47)] {
            for mode in 0..5u8 {
                let pixels: Vec<[u8; 4]> = (0..cols * rows)
                    .map(|i| {
                        let (x, y) = (i % cols, i / cols);
                        let a = match mode {
                            0 => 0,
                            1 => 255,
                            2 => if (x * 3 + y * 5) % 11 == 0 { 255 } else { 0 },
                            3 => {
                                let dx = x as isize - (cols / 2) as isize;
                                let dy = y as isize - (rows / 2) as isize;
                                let d2 = dx * dx + dy * dy;
                                if d2 < 25 { 255 } else if d2 < 45 { (d2 * 5) as u8 } else { 0 }
                            }
                            _ => next(),
                        };
                        [0, 0, 0, a]
                    })
                    .collect();
                let content = Content { pixels: &pixels, columns: cols, rows, origin: [0.; 2], density: [1.; 2] };
                for &radius in &[0.25f32, 1.0, 3.5, 8.0, 15.75] {
                    for shrink in [false, true] {
                        assert_eq!(
                            spread(&content, radius, shrink),
                            spread_reference(&content, radius, shrink),
                            "mismatch cols={cols} rows={rows} mode={mode} radius={radius} shrink={shrink}"
                        );
                    }
                }
            }
        }
    }

    #[test]
    fn soften_matches_reference_within_one_lsb() {
        let mut state = 0x1234_5678u32;
        let mut next = || {
            state = state.wrapping_mul(1664525).wrapping_add(1013904223);
            (state >> 24) as u8
        };
        for &(cols, rows) in &[(1usize, 1usize), (17, 13), (64, 48)] {
            for sparse in [true, false] {
                let base: Vec<f32> = (0..cols * rows)
                    .map(|i| {
                        let (x, y) = (i % cols, i / cols);
                        if sparse && (x < cols / 3 || x >= 2 * cols / 3 || y < rows / 3 || y >= 2 * rows / 3) {
                            0.0
                        } else {
                            f32::from(next())
                        }
                    })
                    .collect();
                for &sigma in &[0.5f32, 1.5, 4.0, 12.0] {
                    for inverted in [false, true] {
                        let color = |alpha: f32| {
                            let cover = (alpha / 255.).clamp(0., 1.);
                            let cover = if inverted { 1. - cover } else { cover };
                            let a = (cover * 255. + 0.5) as u8;
                            [a, a / 2, a / 4, a]
                        };
                        let mut p_fast = base.clone();
                        let mut p_ref = base.clone();
                        let mut out_fast = vec![[0u8; 4]; cols * rows];
                        let mut out_ref = vec![[0u8; 4]; cols * rows];
                        soften(&mut p_fast, cols, sigma, &mut out_fast, color);
                        soften_reference(&mut p_ref, cols, sigma, &mut out_ref, color);
                        for (a, b) in out_fast.iter().zip(&out_ref) {
                            for ch in 0..4 {
                                assert!(a[ch].abs_diff(b[ch]) <= 1, "cols={cols} rows={rows} sigma={sigma} a={a:?} b={b:?}");
                            }
                        }
                    }
                }
            }
        }
    }
}
