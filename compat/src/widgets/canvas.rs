//! Canvas widget, grid markers, and geometric shapes using shared ktui world data.
use crate::{
    prelude::{Buffer, Color, Line as TextLine, Rect, Style, Widget},
    symbols::{
        self, Marker,
        braille::BRAILLE,
        pixel::{OCTANTS, QUADRANTS, SEXTANTS},
    },
    widgets::{Block, BlockExt},
};
use std::fmt;

include!(concat!(env!("OUT_DIR"), "/world.rs"));

pub trait Shape {
    fn draw(&self, painter: &mut Painter);
}

#[derive(Debug, Default, Clone, PartialEq)]
pub struct Label<'a> {
    x: f64,
    y: f64,
    line: TextLine<'a>,
}

#[derive(Debug)]
struct Layer {
    contents: Vec<LayerCell>,
}

#[derive(Debug)]
struct LayerCell {
    symbol: Option<char>,
    fg: Option<Color>,
    bg: Option<Color>,
}

trait Grid: fmt::Debug {
    fn resolution(&self) -> (f64, f64);
    fn paint(&mut self, x: usize, y: usize, color: Color);
    fn save(&self) -> Layer;
    fn reset(&mut self);
}

#[derive(Copy, Clone, Debug, Default)]
struct PatternCell {
    pattern: u8,
    color: Option<Color>,
}

#[derive(Debug)]
struct PatternGrid<const W: usize, const H: usize> {
    width: u16,
    height: u16,
    cells: Vec<PatternCell>,
    char_table: &'static [char],
}

impl<const W: usize, const H: usize> PatternGrid<W, H> {
    fn new(width: u16, height: u16, char_table: &'static [char]) -> Self {
        Self {
            width,
            height,
            cells: vec![PatternCell::default(); usize::from(width) * usize::from(height)],
            char_table,
        }
    }
}

impl<const W: usize, const H: usize> Grid for PatternGrid<W, H> {
    fn resolution(&self) -> (f64, f64) {
        (
            f64::from(self.width) * W as f64,
            f64::from(self.height) * H as f64,
        )
    }
    fn save(&self) -> Layer {
        Layer {
            contents: self
                .cells
                .iter()
                .map(|&c| LayerCell {
                    symbol: (c.pattern != 0).then(|| self.char_table[usize::from(c.pattern)]),
                    fg: c.color,
                    bg: None,
                })
                .collect(),
        }
    }
    fn reset(&mut self) {
        self.cells.fill_with(Default::default);
    }
    fn paint(&mut self, x: usize, y: usize, color: Color) {
        let index = y
            .saturating_div(H)
            .saturating_mul(usize::from(self.width))
            .saturating_add(x.saturating_div(W));
        if let Some(cell) = self.cells.get_mut(index) {
            cell.pattern |= 1u8 << ((x % W) + W * (y % H));
            cell.color = Some(color);
        }
    }
}

#[derive(Debug)]
struct CharGrid {
    width: u16,
    height: u16,
    cells: Vec<Option<Color>>,
    cell_char: char,
    apply_color_to_bg: bool,
}

impl CharGrid {
    fn new(width: u16, height: u16, cell_char: char, apply_color_to_bg: bool) -> Self {
        Self {
            width,
            height,
            cells: vec![None; usize::from(width) * usize::from(height)],
            cell_char,
            apply_color_to_bg,
        }
    }
}

impl Grid for CharGrid {
    fn resolution(&self) -> (f64, f64) {
        (f64::from(self.width), f64::from(self.height))
    }
    fn save(&self) -> Layer {
        Layer {
            contents: self
                .cells
                .iter()
                .map(|&color| LayerCell {
                    symbol: color.map(|_| self.cell_char),
                    fg: color,
                    bg: color.filter(|_| self.apply_color_to_bg),
                })
                .collect(),
        }
    }
    fn reset(&mut self) {
        self.cells.fill(None);
    }
    fn paint(&mut self, x: usize, y: usize, color: Color) {
        let index = y.saturating_mul(usize::from(self.width)).saturating_add(x);
        if let Some(c) = self.cells.get_mut(index) {
            *c = Some(color);
        }
    }
}

#[derive(Debug)]
struct HalfBlockGrid {
    width: u16,
    height: u16,
    pixels: Vec<Option<Color>>,
}

impl HalfBlockGrid {
    fn new(width: u16, height: u16) -> Self {
        Self {
            width,
            height,
            pixels: vec![None; usize::from(width) * usize::from(height) * 2],
        }
    }
}

impl Grid for HalfBlockGrid {
    fn resolution(&self) -> (f64, f64) {
        (f64::from(self.width), f64::from(self.height) * 2.0)
    }
    fn save(&self) -> Layer {
        let w = usize::from(self.width);
        let mut contents = Vec::with_capacity(w * usize::from(self.height));
        for row in 0..usize::from(self.height) {
            let upper = &self.pixels[(2 * row) * w..(2 * row + 1) * w];
            let lower = &self.pixels[(2 * row + 1) * w..(2 * row + 2) * w];
            for (&u, &l) in upper.iter().zip(lower) {
                let (symbol, fg, bg) = match (u, l) {
                    (None, None) => (None, None, None),
                    (None, Some(c)) => (Some(symbols::half_block::LOWER), Some(c), None),
                    (Some(c), None) => (Some(symbols::half_block::UPPER), Some(c), None),
                    (Some(u), Some(l)) if u == l => {
                        (Some(symbols::half_block::FULL), Some(u), Some(l))
                    }
                    (Some(u), Some(l)) => (Some(symbols::half_block::UPPER), Some(u), Some(l)),
                };
                contents.push(LayerCell { symbol, fg, bg });
            }
        }
        Layer { contents }
    }
    fn reset(&mut self) {
        self.pixels.fill(None);
    }
    fn paint(&mut self, x: usize, y: usize, color: Color) {
        let w = usize::from(self.width);
        if x < w && y < usize::from(self.height) * 2 {
            self.pixels[y * w + x] = Some(color);
        }
    }
}

#[derive(Debug)]
pub struct Painter<'a, 'b> {
    context: &'a mut Context<'b>,
    scale: Option<(f64, f64)>,
}

impl Painter<'_, '_> {
    pub fn get_point(&self, x: f64, y: f64) -> Option<(usize, usize)> {
        let [left, right] = self.context.x_bounds;
        let [bottom, top] = self.context.y_bounds;
        if !x.is_finite() || !y.is_finite() || x < left || x > right || y < bottom || y > top {
            return None;
        }
        let (sx, sy) = self.scale?;
        Some((((x - left) * sx + 0.5) as usize, ((top - y) * sy + 0.5) as usize))
    }
    pub fn paint(&mut self, x: usize, y: usize, color: Color) {
        self.context.grid.paint(x, y, color);
    }
    pub const fn bounds(&self) -> (&[f64; 2], &[f64; 2]) {
        (&self.context.x_bounds, &self.context.y_bounds)
    }
}

impl<'a, 'b> From<&'a mut Context<'b>> for Painter<'a, 'b> {
    fn from(context: &'a mut Context<'b>) -> Self {
        let (rx, ry) = context.grid.resolution();
        let w = context.x_bounds[1] - context.x_bounds[0];
        let h = context.y_bounds[1] - context.y_bounds[0];
        let scale = (w > 0.0 && h > 0.0).then_some(((rx - 1.0) / w, (ry - 1.0) / h));
        Self { context, scale }
    }
}

#[derive(Debug)]
pub struct Context<'a> {
    width: u16,
    height: u16,
    x_bounds: [f64; 2],
    y_bounds: [f64; 2],
    grid: Box<dyn Grid>,
    dirty: bool,
    layers: Vec<Layer>,
    labels: Vec<Label<'a>>,
}

impl<'a> Context<'a> {
    pub fn new(
        width: u16,
        height: u16,
        x_bounds: [f64; 2],
        y_bounds: [f64; 2],
        marker: Marker,
    ) -> Self {
        Self {
            width,
            height,
            x_bounds,
            y_bounds,
            grid: Self::marker_to_grid(width, height, marker),
            dirty: false,
            layers: Vec::new(),
            labels: Vec::new(),
        }
    }
    fn marker_to_grid(width: u16, height: u16, marker: Marker) -> Box<dyn Grid> {
        let dot = symbols::DOT.chars().next().unwrap();
        let block = symbols::block::FULL.chars().next().unwrap();
        let bar = symbols::bar::HALF.chars().next().unwrap();
        match marker {
            Marker::Block => Box::new(CharGrid::new(width, height, block, true)),
            Marker::Bar => Box::new(CharGrid::new(width, height, bar, false)),
            Marker::Braille => Box::new(PatternGrid::<2, 4>::new(width, height, &BRAILLE)),
            Marker::HalfBlock => Box::new(HalfBlockGrid::new(width, height)),
            Marker::Quadrant => Box::new(PatternGrid::<2, 2>::new(width, height, &QUADRANTS)),
            Marker::Sextant => Box::new(PatternGrid::<2, 3>::new(width, height, &SEXTANTS)),
            Marker::Octant => Box::new(PatternGrid::<2, 4>::new(width, height, &OCTANTS)),
            Marker::Custom(ch) => Box::new(CharGrid::new(width, height, ch, false)),
            Marker::Dot => Box::new(CharGrid::new(width, height, dot, false)),
        }
    }
    pub fn marker(&mut self, marker: Marker) {
        self.finish();
        self.grid = Self::marker_to_grid(self.width, self.height, marker);
    }
    pub fn draw<S: Shape>(&mut self, shape: &S) {
        self.dirty = true;
        let mut painter = Painter::from(self);
        shape.draw(&mut painter);
    }
    pub fn layer(&mut self) {
        self.layers.push(self.grid.save());
        self.grid.reset();
        self.dirty = false;
    }
    pub fn print<T: Into<TextLine<'a>>>(&mut self, x: f64, y: f64, line: T) {
        self.labels.push(Label {
            x,
            y,
            line: line.into(),
        });
    }
    fn finish(&mut self) {
        if self.dirty {
            self.layer();
        }
    }
}

#[derive(Debug, Clone, PartialEq)]
pub struct Canvas<'a, F>
where
    F: Fn(&mut Context),
{
    block: Option<Block<'a>>,
    x_bounds: [f64; 2],
    y_bounds: [f64; 2],
    paint_func: Option<F>,
    background_color: Color,
    marker: Marker,
}

impl<F: Fn(&mut Context)> Default for Canvas<'_, F> {
    fn default() -> Self {
        Self {
            block: None,
            x_bounds: [0.0, 0.0],
            y_bounds: [0.0, 0.0],
            paint_func: None,
            background_color: Color::Reset,
            marker: Marker::Braille,
        }
    }
}

impl<'a, F: Fn(&mut Context)> Canvas<'a, F> {
    #[must_use]
    pub fn block(mut self, block: Block<'a>) -> Self {
        self.block = Some(block);
        self
    }
    #[must_use]
    pub const fn x_bounds(mut self, bounds: [f64; 2]) -> Self {
        self.x_bounds = bounds;
        self
    }
    #[must_use]
    pub const fn y_bounds(mut self, bounds: [f64; 2]) -> Self {
        self.y_bounds = bounds;
        self
    }
    #[must_use]
    pub fn paint(mut self, f: F) -> Self {
        self.paint_func = Some(f);
        self
    }
    #[must_use]
    pub const fn background_color(mut self, color: Color) -> Self {
        self.background_color = color;
        self
    }
    #[must_use]
    pub const fn marker(mut self, marker: Marker) -> Self {
        self.marker = marker;
        self
    }
}

impl<F: Fn(&mut Context)> Widget for Canvas<'_, F> {
    fn render(self, area: Rect, buf: &mut Buffer) {
        Widget::render(&self, area, buf);
    }
}

impl<F: Fn(&mut Context)> Widget for &Canvas<'_, F> {
    fn render(self, area: Rect, buf: &mut Buffer) {
        let area = area.intersection(buf.area);
        if area.is_empty() {
            return;
        }
        self.block.as_ref().render(area, buf);
        let canvas_area = self.block.inner_if_some(area);
        if canvas_area.is_empty() {
            return;
        }
        buf.set_style(canvas_area, Style::default().bg(self.background_color));
        let Some(ref painter) = self.paint_func else {
            return;
        };
        let mut ctx = Context::new(
            canvas_area.width,
            canvas_area.height,
            self.x_bounds,
            self.y_bounds,
            self.marker,
        );
        painter(&mut ctx);
        ctx.finish();

        let width = usize::from(canvas_area.width);
        for layer in ctx.layers {
            for (index, layer_cell) in layer.contents.iter().enumerate() {
                let x = (index % width) as u16 + canvas_area.left();
                let y = (index / width) as u16 + canvas_area.top();
                let cell = &mut buf[(x, y)];
                if let Some(symbol) = layer_cell.symbol {
                    cell.set_char(symbol);
                }
                if let Some(fg) = layer_cell.fg {
                    cell.set_fg(fg);
                }
                if let Some(bg) = layer_cell.bg {
                    cell.set_bg(bg);
                }
            }
        }
        let [left, right] = self.x_bounds;
        let [bottom, top] = self.y_bounds;
        let x_span = (right - left).abs();
        let y_span = (top - bottom).abs();
        let rx = f64::from(canvas_area.width - 1);
        let ry = f64::from(canvas_area.height - 1);
        for label in ctx
            .labels
            .iter()
            .filter(|l| l.x >= left && l.x <= right && l.y <= top && l.y >= bottom)
        {
            let x = ((label.x - left) * rx / x_span) as u16 + canvas_area.left();
            let y = ((top - label.y) * ry / y_span) as u16 + canvas_area.top();
            buf.set_line(x, y, &label.line, canvas_area.right() - x);
        }
    }
}

// Cohen-Sutherland line clipping against [xmin, xmax] x [ymin, ymax].
fn outcode(x: f64, y: f64, xmin: f64, xmax: f64, ymin: f64, ymax: f64) -> u8 {
    let mut c = 0u8;
    if x < xmin {
        c |= 1;
    } else if x > xmax {
        c |= 2;
    }
    if y < ymin {
        c |= 4;
    } else if y > ymax {
        c |= 8;
    }
    c
}

fn clip_line(
    &[xmin, xmax]: &[f64; 2],
    &[ymin, ymax]: &[f64; 2],
    mut ax: f64,
    mut ay: f64,
    mut bx: f64,
    mut by: f64,
) -> Option<(f64, f64, f64, f64)> {
    if !(xmin < xmax && ymin < ymax)
        || ![ax, ay, bx, by, xmin, xmax, ymin, ymax]
            .iter()
            .all(|v| v.is_finite())
    {
        return None;
    }
    let mut a = outcode(ax, ay, xmin, xmax, ymin, ymax);
    let mut b = outcode(bx, by, xmin, xmax, ymin, ymax);
    for _ in 0..9 {
        if (a | b) == 0 {
            return Some((ax, ay, bx, by));
        }
        if (a & b) != 0 {
            return None;
        }
        let side = if a != 0 { a } else { b };
        let (mut x, mut y, dx, dy) = if a != 0 {
            (ax, ay, bx - ax, by - ay)
        } else {
            (bx, by, ax - bx, ay - by)
        };
        if !dx.is_finite() || !dy.is_finite() {
            return None;
        }
        if (side & 3) != 0 {
            let edge = if (side & 1) != 0 { xmin } else { xmax };
            y += (edge - x) * dy / dx;
            x = edge;
        } else {
            let edge = if (side & 4) != 0 { ymin } else { ymax };
            x += (edge - y) * dx / dy;
            y = edge;
        }
        if !x.is_finite() || !y.is_finite() {
            return None;
        }
        if a != 0 {
            ax = x;
            ay = y;
            a = outcode(x, y, xmin, xmax, ymin, ymax);
        } else {
            bx = x;
            by = y;
            b = outcode(x, y, xmin, xmax, ymin, ymax);
        }
    }
    None
}

fn for_each_line_point(x1: usize, y1: usize, x2: usize, y2: usize, mut f: impl FnMut(usize, usize)) {
    let dx = x2.abs_diff(x1);
    let dy = y2.abs_diff(y1);
    if dx == 0 {
        for y in y1.min(y2)..=y1.max(y2) {
            f(x1, y);
        }
    } else if dy == 0 {
        for x in x1.min(x2)..=x1.max(x2) {
            f(x, y1);
        }
    } else if dy < dx {
        let (x1, y1, x2, y2) = if x1 > x2 { (x2, y2, x1, y1) } else { (x1, y1, x2, y2) };
        let (dx, dy) = ((x2 - x1) as isize, (y2 as isize - y1 as isize).abs());
        let mut d = 2 * dy - dx;
        let mut y = y1;
        for x in x1..=x2 {
            f(x, y);
            if d > 0 {
                y = if y1 > y2 { y.saturating_sub(1) } else { y.saturating_add(1) };
                d -= 2 * dx;
            }
            d += 2 * dy;
        }
    } else {
        let (x1, y1, x2, y2) = if y1 > y2 { (x2, y2, x1, y1) } else { (x1, y1, x2, y2) };
        let (dx, dy) = ((x2 as isize - x1 as isize).abs(), (y2 - y1) as isize);
        let mut d = 2 * dx - dy;
        let mut x = x1;
        for y in y1..=y2 {
            f(x, y);
            if d > 0 {
                x = if x1 > x2 { x.saturating_sub(1) } else { x.saturating_add(1) };
                d -= 2 * dy;
            }
            d += 2 * dx;
        }
    }
}

fn draw_line(painter: &mut Painter, x1: usize, y1: usize, x2: usize, y2: usize, color: Color) {
    for_each_line_point(x1, y1, x2, y2, |x, y| painter.paint(x, y, color));
}

#[derive(Debug, Default, Clone, PartialEq)]
pub struct Line {
    pub x1: f64,
    pub y1: f64,
    pub x2: f64,
    pub y2: f64,
    pub color: Color,
}

impl Line {
    pub const fn new(x1: f64, y1: f64, x2: f64, y2: f64, color: Color) -> Self {
        Self { x1, y1, x2, y2, color }
    }
}

impl Shape for Line {
    fn draw(&self, painter: &mut Painter) {
        let (xb, yb) = painter.bounds();
        let Some((wx1, wy1, wx2, wy2)) = clip_line(xb, yb, self.x1, self.y1, self.x2, self.y2)
        else {
            return;
        };
        let (Some((x1, y1)), Some((x2, y2))) = (painter.get_point(wx1, wy1), painter.get_point(wx2, wy2))
        else {
            return;
        };
        draw_line(painter, x1, y1, x2, y2, self.color);
    }
}

pub(crate) struct Polyline<'a> {
    pub coords: &'a [(f64, f64)],
    pub color: Color,
}

impl Shape for Polyline<'_> {
    fn draw(&self, painter: &mut Painter) {
        let Some(&(mut x1, mut y1)) = self.coords.first() else {
            return;
        };
        let mut start = painter.get_point(x1, y1);
        if let Some((x, y)) = start {
            painter.paint(x, y, self.color);
        }
        for &(x2, y2) in &self.coords[1..] {
            let end = painter.get_point(x2, y2);
            if let (Some((gx1, gy1)), Some((gx2, gy2))) = (start, end) {
                draw_line(painter, gx1, gy1, gx2, gy2, self.color);
            } else {
                if let Some((x, y)) = end {
                    painter.paint(x, y, self.color);
                }
                Line::new(x1, y1, x2, y2, self.color).draw(painter);
            }
            (x1, y1, start) = (x2, y2, end);
        }
    }
}

#[derive(Debug, Clone, PartialEq)]
pub struct FilledLine {
    pub x1: f64,
    pub y1: f64,
    pub x2: f64,
    pub y2: f64,
    pub fill_to_y: f64,
    pub color: Color,
}

impl FilledLine {
    pub const fn new(x1: f64, y1: f64, x2: f64, y2: f64, fill_to_y: f64, color: Color) -> Self {
        Self { x1, y1, x2, y2, fill_to_y, color }
    }
}

impl Shape for FilledLine {
    fn draw(&self, painter: &mut Painter) {
        let (xb, yb) = painter.bounds();
        let Some((wx1, wy1, wx2, wy2)) = clip_line(xb, yb, self.x1, self.y1, self.x2, self.y2)
        else {
            return;
        };
        let (Some((x1, y1)), Some((x2, y2))) = (painter.get_point(wx1, wy1), painter.get_point(wx2, wy2))
        else {
            return;
        };
        let y_fill = self.fill_to_y.clamp(yb[0], yb[1]);
        let Some((_, y_fill)) = painter.get_point(wx1, y_fill) else {
            return;
        };
        let mut active: Option<(usize, usize, usize)> = None;
        for_each_line_point(x1, y1, x2, y2, |x, y| {
            let lo = y.min(y_fill);
            let hi = y.max(y_fill);
            match active {
                Some((cx, clo, chi)) if cx == x => active = Some((cx, clo.min(lo), chi.max(hi))),
                Some((cx, clo, chi)) => {
                    for py in clo..=chi {
                        painter.paint(cx, py, self.color);
                    }
                    active = Some((x, lo, hi));
                }
                None => active = Some((x, lo, hi)),
            }
        });
        if let Some((cx, clo, chi)) = active {
            for py in clo..=chi {
                painter.paint(cx, py, self.color);
            }
        }
    }
}

#[derive(Debug, Default, Clone, PartialEq)]
pub struct Points<'a> {
    pub coords: &'a [(f64, f64)],
    pub color: Color,
}

impl<'a> Points<'a> {
    pub const fn new(coords: &'a [(f64, f64)], color: Color) -> Self {
        Self { coords, color }
    }
}

impl Shape for Points<'_> {
    fn draw(&self, painter: &mut Painter) {
        for &(x, y) in self.coords {
            if let Some((px, py)) = painter.get_point(x, y) {
                painter.paint(px, py, self.color);
            }
        }
    }
}

#[derive(Debug, Default, Clone, PartialEq)]
pub struct Rectangle {
    pub x: f64,
    pub y: f64,
    pub width: f64,
    pub height: f64,
    pub color: Color,
}

impl Rectangle {
    pub const fn new(x: f64, y: f64, width: f64, height: f64, color: Color) -> Self {
        Self { x, y, width, height, color }
    }
}

impl Shape for Rectangle {
    fn draw(&self, painter: &mut Painter) {
        for line in [
            Line::new(self.x, self.y, self.x, self.y + self.height, self.color),
            Line::new(
                self.x,
                self.y + self.height,
                self.x + self.width,
                self.y + self.height,
                self.color,
            ),
            Line::new(
                self.x + self.width,
                self.y,
                self.x + self.width,
                self.y + self.height,
                self.color,
            ),
            Line::new(self.x, self.y, self.x + self.width, self.y, self.color),
        ] {
            line.draw(painter);
        }
    }
}

#[derive(Debug, Default, Clone, PartialEq)]
pub struct Circle {
    pub x: f64,
    pub y: f64,
    pub radius: f64,
    pub color: Color,
}

impl Circle {
    pub const fn new(x: f64, y: f64, radius: f64, color: Color) -> Self {
        Self { x, y, radius, color }
    }
}

impl Shape for Circle {
    fn draw(&self, painter: &mut Painter<'_, '_>) {
        let (&[left, right], &[bottom, top]) = painter.bounds();
        if right <= left || top <= bottom {
            return;
        }
        let Some((sx, sy)) = painter.scale else { return };
        let (sx, sy) = (2.0 * sx, 2.0 * sy);
        let (max_x, max_y) = ((right - left) * sx, (top - bottom) * sy);
        let cx = ((self.x - left) * sx).round();
        let cy = ((top - self.y) * sy).round();
        let rx = self.radius.abs() * sx;
        let ry = self.radius.abs() * sy;
        if ![cx, cy, rx, ry].iter().all(|v| v.is_finite()) {
            return;
        }
        let min_x = f64::max(-cx, cx - max_x).max(0.0);
        let min_y = f64::max(-cy, cy - max_y).max(0.0);
        if min_x > rx + 1.0 || min_y > ry + 1.0 {
            return;
        }
        let rad = rx.max(ry).max(1.0);
        let exp = ((rad * rad).to_bits() >> 52) as i32 - 1023;
        let Some(bits) = u32::try_from(58 - exp).ok().map(|b| b.min(32)) else {
            return;
        };
        let mut dots = MirroredDots {
            painter,
            color: self.color,
            center: (cx as i64, cy as i64),
            max: (max_x as i64, max_y as i64),
            min_offset: (min_x as i64, min_y as i64),
            max_offset: (
                f64::max(cx, max_x - cx) as i64,
                f64::max(cy, max_y - cy) as i64,
            ),
        };
        if rx == 0.0 || ry == 0.0 {
            dots.paint_line(rx, ry);
        } else {
            dots.walk(rx, ry, bits);
        }
    }
}

struct MirroredDots<'a, 'b, 'c> {
    painter: &'a mut Painter<'b, 'c>,
    color: Color,
    center: (i64, i64),
    max: (i64, i64),
    min_offset: (i64, i64),
    max_offset: (i64, i64),
}

impl MirroredDots<'_, '_, '_> {
    fn paint(&mut self, dx: i64, dy: i64) {
        let (cx, cy) = self.center;
        for (x, y) in [(cx + dx, cy + dy), (cx - dx, cy + dy), (cx + dx, cy - dy), (cx - dx, cy - dy)]
        {
            if (0..=self.max.0).contains(&x) && (0..=self.max.1).contains(&y) {
                self.painter.paint((x / 2) as usize, (y / 2) as usize, self.color);
            }
        }
    }
    fn paint_line(&mut self, rx: f64, ry: f64) {
        let end_x = self.max_offset.0.min((rx + 1.0).floor() as i64);
        let end_y = self.max_offset.1.min((ry + 1.0).floor() as i64);
        let mut dy = first_offset(self.center.1, self.min_offset.1);
        while dy <= end_y {
            let mut dx = first_offset(self.center.0, self.min_offset.0);
            while dx <= end_x {
                self.paint(dx, dy);
                dx += 2;
            }
            dy += 2;
        }
    }
    fn walk(&mut self, a: f64, b: f64, bits: u32) {
        let (min_x, min_y) = self.min_offset;
        let (max_x, max_y) = self.max_offset;
        let scale = (1_u64 << bits) as f64;
        let a2 = (a * a * scale).round() as i128;
        let b2 = (b * b * scale).round() as i128;
        if a2 == 0 || b2 == 0 {
            self.paint_line(a, b);
            return;
        }
        let one = 1_i128 << bits;
        let eq = |x: i64, y: i64| {
            let (x, y) = (i128::from(x), i128::from(y));
            one * (b2 * x * x + a2 * y * y) - a2 * b2
        };
        let axis = self.center.0 & 1;
        let top = b as i64;
        let mut dy = first_offset(self.center.1, min_y);
        let near = (dy - 1).max(0);
        if eq(0, near) > 0 {
            return;
        }
        let mut dx = last_offset_where(axis, a as i64 + 1, |dx| eq((dx - 1).max(0), near) <= 0);
        if dx > max_x {
            dx = max_x;
            let first_row = dy;
            dy = 2 + last_offset_where(first_row - 2, b as i64 + 1, |dy| {
                dy < first_row || eq(dx + 1, dy + 1) < 0
            });
        }
        let (x, y) = (i128::from(dx - 1), i128::from(dy + 1));
        let mut corner = eq(dx - 1, dy + 1);
        let mut next_row = one * a2 * (4 * y + 4);
        let mut next_col = one * b2 * (4 - 4 * x);
        let (row_change, col_change) = (8 * one * a2, 8 * one * b2);
        while dy <= max_y && dx >= min_x {
            self.paint(dx, dy);
            if dx == axis {
                if dy + 1 > top {
                    break;
                }
                dy += 2;
                continue;
            }
            if corner == 0 {
                self.paint(dx - 2, dy);
                self.paint(dx, dy + 2);
            }
            let (row, col) = (corner <= 0, corner >= 0);
            if row {
                dy += 2;
                corner += next_row;
                next_row += row_change;
            }
            if col {
                dx -= 2;
                corner += next_col;
                next_col += col_change;
            }
        }
    }
}

const fn first_offset(center: i64, min: i64) -> i64 {
    min + ((min - center) & 1)
}

fn last_offset_where(low: i64, high: i64, reaches: impl Fn(i64) -> bool) -> i64 {
    let (mut low, mut high) = (low, high.max(low));
    high -= (high - low) & 1;
    while low < high {
        let mid = low + (high - low) / 4 * 2 + 2;
        if reaches(mid) {
            low = mid;
        } else {
            high = mid - 2;
        }
    }
    low
}

#[derive(Debug, Default, Clone, PartialEq)]
pub struct Area<'a> {
    pub vertices: &'a [(f64, f64)],
    pub color: Color,
    pub fill: bool,
}

impl<'a> Area<'a> {
    pub const fn new(vertices: &'a [(f64, f64)], color: Color, fill: bool) -> Self {
        Self { vertices, color, fill }
    }
}

fn clip_polygon_edge(points: &[(f64, f64)], vertical: bool, lower: bool, bound: f64) -> Vec<(f64, f64)> {
    let mut result = Vec::new();
    let Some(&mut mut prev) = points.last().copied().as_mut() else {
        return result;
    };
    for &p in points {
        let a = if vertical { prev.0 } else { prev.1 };
        let b = if vertical { p.0 } else { p.1 };
        let in_a = if lower { a >= bound } else { a <= bound };
        let in_b = if lower { b >= bound } else { b <= bound };
        if in_a != in_b {
            let t = (bound - a) / (b - a);
            if vertical {
                result.push((bound, prev.1 + t * (p.1 - prev.1)));
            } else {
                result.push((prev.0 + t * (p.0 - prev.0), bound));
            }
        }
        if in_b {
            result.push(p);
        }
        prev = p;
    }
    result
}

impl Shape for Area<'_> {
    fn draw(&self, painter: &mut Painter) {
        if self.vertices.is_empty()
            || self.vertices.iter().any(|&(x, y)| !x.is_finite() || !y.is_finite())
        {
            return;
        }
        let (&[xmin, xmax], &[ymin, ymax]) = painter.bounds();
        let left = clip_polygon_edge(self.vertices, true, true, xmin);
        let right = clip_polygon_edge(&left, true, false, xmax);
        let bottom = clip_polygon_edge(&right, false, true, ymin);
        let clipped = clip_polygon_edge(&bottom, false, false, ymax);
        if clipped.is_empty() {
            return;
        }
        let Some(vertices) = clipped
            .iter()
            .map(|&(x, y)| painter.get_point(x, y))
            .collect::<Option<Vec<_>>>()
        else {
            return;
        };
        let Some(&last) = vertices.last() else { return };
        let mut prev = last;
        for &cur in &vertices {
            draw_line(painter, prev.0, prev.1, cur.0, cur.1, self.color);
            prev = cur;
        }
        if !self.fill {
            return;
        }
        let (y_min, y_max) = vertices
            .iter()
            .fold((usize::MAX, 0), |(lo, hi), &(_, y)| (lo.min(y), hi.max(y)));
        let mut xs = Vec::with_capacity(vertices.len());
        for y in y_min..=y_max {
            xs.clear();
            prev = last;
            for &(x2, y2) in &vertices {
                let (x1, y1) = prev;
                prev = (x2, y2);
                if y1 == y2 {
                    continue;
                }
                if (y1 <= y && y < y2) || (y2 <= y && y < y1) {
                    let cross = (x1 as isize
                        + (y as isize - y1 as isize) * (x2 as isize - x1 as isize)
                            / (y2 as isize - y1 as isize)) as usize;
                    xs.push(cross);
                }
            }
            xs.sort_unstable();
            for pair in xs.chunks_exact(2) {
                for x in pair[0]..=pair[1] {
                    painter.paint(x, y, self.color);
                }
            }
        }
    }
}

#[derive(Debug, Default, strum::Display, strum::EnumString, Clone, Copy, Eq, PartialEq, Hash)]
pub enum MapResolution {
    #[default]
    Low,
    High,
}

impl MapResolution {
    const fn data(self) -> &'static [(f64, f64)] {
        match self {
            Self::Low => &WORLD_LOW_RESOLUTION,
            Self::High => &WORLD_HIGH_RESOLUTION,
        }
    }
}

#[derive(Debug, Default, Clone, Eq, PartialEq, Hash)]
pub struct Map {
    pub resolution: MapResolution,
    pub color: Color,
}

impl Shape for Map {
    fn draw(&self, painter: &mut Painter) {
        for &(x, y) in self.resolution.data() {
            if let Some((px, py)) = painter.get_point(x, y) {
                painter.paint(px, py, self.color);
            }
        }
    }
}
