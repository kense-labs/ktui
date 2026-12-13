//! Cartesian charts with scatter, line, bar, and area datasets backed by ktui layout.
use crate::{
    layout::{Alignment, Constraint, Flex, Layout, Position, Rect},
    prelude::{Buffer, Color, Line, Style, Styled, Widget},
    symbols,
    widgets::{
        Block, BlockExt,
        canvas::{Canvas, FilledLine, Line as CanvasLine, Points, Polyline},
    },
};

#[derive(Debug, Default, Clone, PartialEq)]
pub struct Axis<'a> {
    title: Option<Line<'a>>,
    bounds: [f64; 2],
    labels: Vec<Line<'a>>,
    style: Style,
    labels_alignment: Alignment,
}

impl<'a> Axis<'a> {
    #[must_use]
    pub fn title<T: Into<Line<'a>>>(mut self, title: T) -> Self {
        self.title = Some(title.into());
        self
    }
    #[must_use]
    pub const fn bounds(mut self, bounds: [f64; 2]) -> Self {
        self.bounds = bounds;
        self
    }
    #[must_use]
    pub fn labels<L>(mut self, labels: L) -> Self
    where
        L: IntoIterator,
        L::Item: Into<Line<'a>>,
    {
        self.labels = labels.into_iter().map(Into::into).collect();
        self
    }
    #[must_use]
    pub fn style<S: Into<Style>>(mut self, style: S) -> Self {
        self.style = style.into();
        self
    }
    #[must_use]
    pub const fn labels_alignment(mut self, alignment: Alignment) -> Self {
        self.labels_alignment = alignment;
        self
    }
}

impl Styled for Axis<'_> {
    type Item = Self;
    fn style(&self) -> Style {
        self.style
    }
    fn set_style<S: Into<Style>>(self, style: S) -> Self {
        self.style(style)
    }
}

#[derive(Debug, Default, strum::Display, strum::EnumString, Clone, Copy, Eq, PartialEq, Hash)]
pub enum GraphType {
    #[default]
    Scatter,
    Line,
    Bar,
    Area,
}

#[derive(Debug, Default, Clone, Copy, Eq, PartialEq)]
pub enum LegendPosition {
    Top,
    #[default]
    TopRight,
    TopLeft,
    Left,
    Right,
    Bottom,
    BottomRight,
    BottomLeft,
}

impl LegendPosition {
    fn layout(
        self,
        area: Rect,
        legend_width: u16,
        legend_height: u16,
        x_title_width: u16,
        y_title_width: u16,
    ) -> Option<Rect> {
        let mut margin = i32::from(area.height - legend_height);
        if x_title_width != 0 {
            margin -= 1;
        }
        if y_title_width != 0 {
            margin -= 1;
        }
        if margin < 0 {
            return None;
        }
        let (x, y) = match self {
            Self::TopRight => {
                let dy = u16::from(legend_width + y_title_width > area.width);
                (area.right() - legend_width, area.top() + dy)
            }
            Self::TopLeft => (area.left(), area.top() + u16::from(y_title_width != 0)),
            Self::Top => {
                let x = (area.width - legend_width) / 2;
                let dy = u16::from(area.left() + y_title_width > x);
                (area.left() + x, area.top() + dy)
            }
            Self::Left | Self::Right => {
                let mut y = (area.height - legend_height) / 2;
                if y_title_width != 0 {
                    y += 1;
                }
                if x_title_width != 0 {
                    y = y.saturating_sub(1);
                }
                let x = if self == Self::Left {
                    area.left()
                } else {
                    area.right() - legend_width
                };
                (x, area.top() + y)
            }
            Self::BottomLeft => {
                let dy = u16::from(x_title_width + legend_width > area.width);
                (area.left(), area.bottom() - legend_height - dy)
            }
            Self::BottomRight => {
                let dy = u16::from(x_title_width != 0);
                (area.right() - legend_width, area.bottom() - legend_height - dy)
            }
            Self::Bottom => {
                let x = area.left() + (area.width - legend_width) / 2;
                let dy = u16::from(x + legend_width > area.right() - x_title_width);
                (x, area.bottom() - legend_height - dy)
            }
        };
        Some(Rect::new(x, y, legend_width, legend_height))
    }
}

#[derive(Debug, Default, Clone, PartialEq)]
pub struct Dataset<'a> {
    name: Option<Line<'a>>,
    data: &'a [(f64, f64)],
    marker: symbols::Marker,
    graph_type: GraphType,
    style: Style,
    fill_to_y: f64,
}

impl<'a> Dataset<'a> {
    #[must_use]
    pub fn name<S: Into<Line<'a>>>(mut self, name: S) -> Self {
        self.name = Some(name.into());
        self
    }
    #[must_use]
    pub const fn data(mut self, data: &'a [(f64, f64)]) -> Self {
        self.data = data;
        self
    }
    #[must_use]
    pub const fn marker(mut self, marker: symbols::Marker) -> Self {
        self.marker = marker;
        self
    }
    #[must_use]
    pub const fn graph_type(mut self, graph_type: GraphType) -> Self {
        self.graph_type = graph_type;
        self
    }
    #[must_use]
    pub fn style<S: Into<Style>>(mut self, style: S) -> Self {
        self.style = style.into();
        self
    }
    #[must_use]
    pub const fn fill_to_y(mut self, fill_to_y: f64) -> Self {
        self.fill_to_y = fill_to_y;
        self
    }
}

impl Styled for Dataset<'_> {
    type Item = Self;
    fn style(&self) -> Style {
        self.style
    }
    fn set_style<S: Into<Style>>(self, style: S) -> Self {
        self.style(style)
    }
}

struct ChartLayout {
    title_x: Option<Position>,
    title_y: Option<Position>,
    label_x: Option<u16>,
    label_y: Option<u16>,
    axis_x: Option<u16>,
    axis_y: Option<u16>,
    legend_area: Option<Rect>,
    graph_area: Rect,
}

#[derive(Debug, Default, Clone, PartialEq)]
pub struct Chart<'a> {
    block: Option<Block<'a>>,
    x_axis: Axis<'a>,
    y_axis: Axis<'a>,
    datasets: Vec<Dataset<'a>>,
    style: Style,
    hidden_legend_constraints: (Constraint, Constraint),
    legend_position: Option<LegendPosition>,
}

styled_widget!(Chart);

impl<'a> Chart<'a> {
    pub fn new(datasets: Vec<Dataset<'a>>) -> Self {
        Self {
            block: None,
            x_axis: Axis::default(),
            y_axis: Axis::default(),
            style: Style::default(),
            datasets,
            hidden_legend_constraints: (Constraint::Ratio(1, 4), Constraint::Ratio(1, 4)),
            legend_position: Some(LegendPosition::default()),
        }
    }
    #[must_use]
    pub fn x_axis(mut self, axis: Axis<'a>) -> Self {
        self.x_axis = axis;
        self
    }
    #[must_use]
    pub fn y_axis(mut self, axis: Axis<'a>) -> Self {
        self.y_axis = axis;
        self
    }
    #[must_use]
    pub const fn hidden_legend_constraints(mut self, constraints: (Constraint, Constraint)) -> Self {
        self.hidden_legend_constraints = constraints;
        self
    }
    #[must_use]
    pub const fn legend_position(mut self, position: Option<LegendPosition>) -> Self {
        self.legend_position = position;
        self
    }

    fn layout(&self, area: Rect) -> Option<ChartLayout> {
        if area.is_empty() {
            return None;
        }
        let mut x = area.left();
        let mut y = area.bottom() - 1;
        let mut label_x = None;
        if !self.x_axis.labels.is_empty() && y > area.top() {
            label_x = Some(y);
            y -= 1;
        }
        let label_y = (!self.y_axis.labels.is_empty()).then_some(x);
        x += self.max_width_of_labels_left_of_y_axis(area, !self.y_axis.labels.is_empty());
        let mut axis_x = None;
        if !self.x_axis.labels.is_empty() && y > area.top() {
            axis_x = Some(y);
            y -= 1;
        }
        let mut axis_y = None;
        if !self.y_axis.labels.is_empty() && x + 1 < area.right() {
            axis_y = Some(x);
            x += 1;
        }
        let graph_area = Rect::new(
            x,
            area.top(),
            area.right().saturating_sub(x),
            y.saturating_sub(area.top()).saturating_add(1),
        );
        let title_x = self.x_axis.title.as_ref().and_then(|t| {
            let w = t.width() as u16;
            (w < graph_area.width && graph_area.height > 2)
                .then_some(Position::new(x + graph_area.width - w, y))
        });
        let title_y = self.y_axis.title.as_ref().and_then(|t| {
            let w = t.width() as u16;
            (w + 1 < graph_area.width && graph_area.height > 2)
                .then_some(Position::new(x, area.top()))
        });
        let mut legend_area = None;
        if let Some(pos) = self.legend_position {
            let legends = self
                .datasets
                .iter()
                .filter_map(|d| Some(d.name.as_ref()?.width() as u16));
            if let Some(inner_w) = legends.clone().max() {
                let lw = inner_w + 2;
                let lh = legends.count() as u16 + 2;
                let [max_w] = Layout::horizontal([self.hidden_legend_constraints.0])
                    .flex(Flex::Start)
                    .areas(graph_area);
                let [max_h] = Layout::vertical([self.hidden_legend_constraints.1])
                    .flex(Flex::Start)
                    .areas(graph_area);
                if inner_w > 0 && lw <= max_w.width && lh <= max_h.height {
                    legend_area = pos.layout(
                        graph_area,
                        lw,
                        lh,
                        title_x
                            .and(self.x_axis.title.as_ref())
                            .map_or(0, |t| t.width() as u16),
                        title_y
                            .and(self.y_axis.title.as_ref())
                            .map_or(0, |t| t.width() as u16),
                    );
                }
            }
        }
        Some(ChartLayout {
            title_x,
            title_y,
            label_x,
            label_y,
            axis_x,
            axis_y,
            legend_area,
            graph_area,
        })
    }

    fn max_width_of_labels_left_of_y_axis(&self, area: Rect, has_y_axis: bool) -> u16 {
        let mut max_w = self
            .y_axis
            .labels
            .iter()
            .map(Line::width)
            .max()
            .unwrap_or(0) as u16;
        if let Some(first) = self.x_axis.labels.first() {
            let fw = first.width() as u16;
            let left = match self.x_axis.labels_alignment {
                Alignment::Left => fw.saturating_sub(u16::from(has_y_axis)),
                Alignment::Center => fw / 2,
                Alignment::Right => 0,
            };
            max_w = max_w.max(left);
        }
        max_w.min(area.width / 3)
    }

    fn x_label_tick(graph_area: Rect, index: u16, label_count: u16) -> u16 {
        let intervals = u32::from(label_count.saturating_sub(1)).max(1);
        let width = u32::from(graph_area.width.saturating_sub(1));
        let offset = ((width * u32::from(index) + intervals / 2) / intervals) as u16;
        graph_area.left().saturating_add(offset)
    }

    fn render_label(buf: &mut Buffer, label: &Line, area: Rect, alignment: Alignment) {
        label.clone().alignment(alignment).render(area, buf);
    }

    fn render_x_labels(&self, buf: &mut Buffer, layout: &ChartLayout, chart_area: Rect) {
        let Some(y) = layout.label_x else { return };
        let labels = &self.x_axis.labels;
        let len = labels.len() as u16;
        if len < 2 {
            return;
        }
        let g = layout.graph_area;
        let step = g.width / len;
        let fw = labels[0].width() as u16;
        let (min_x, max_x) = match self.x_axis.labels_alignment {
            Alignment::Left => (chart_area.left(), g.left()),
            Alignment::Center => (chart_area.left(), g.left() + step.min(fw)),
            Alignment::Right => (g.left().saturating_sub(1), g.left() + step),
        };
        let first_area = Rect::new(min_x, y, max_x - min_x, 1);
        let first_align = match self.x_axis.labels_alignment {
            Alignment::Left => Alignment::Right,
            Alignment::Center => Alignment::Center,
            Alignment::Right => Alignment::Left,
        };
        Self::render_label(buf, &labels[0], first_area, first_align);
        let last_area = Rect::new(g.right() - step, y, step, 1);
        let lo = first_area.right().saturating_add(1);
        let hi = last_area.x.saturating_sub(2);
        for (i, label) in labels[1..labels.len() - 1].iter().enumerate() {
            let idx = i as u16 + 1;
            let tick = Self::x_label_tick(g, idx, len);
            if tick < lo || tick > hi {
                continue;
            }
            let prev = Self::x_label_tick(g, idx - 1, len);
            let next = Self::x_label_tick(g, idx + 1, len);
            let half = (tick - lo)
                .min(hi - tick)
                .min(tick.saturating_sub(prev).saturating_sub(2) / 2)
                .min(next.saturating_sub(tick).saturating_sub(2) / 2);
            Self::render_label(
                buf,
                label,
                Rect::new(tick - half, y, half * 2 + 1, 1),
                Alignment::Center,
            );
        }
        Self::render_label(buf, labels.last().unwrap(), last_area, Alignment::Right);
    }

    fn render_y_labels(&self, buf: &mut Buffer, layout: &ChartLayout, chart_area: Rect) {
        let Some(x) = layout.label_y else { return };
        let labels = &self.y_axis.labels;
        let len = labels.len() as u16;
        if len < 2 {
            return;
        }
        let g = layout.graph_area;
        for (i, label) in labels.iter().enumerate() {
            let dy = i as u16 * (g.height - 1) / (len - 1);
            if dy < g.bottom() {
                let area = Rect::new(
                    x,
                    g.bottom().saturating_sub(1) - dy,
                    (g.left() - chart_area.left()).saturating_sub(1),
                    1,
                );
                Self::render_label(buf, label, area, self.y_axis.labels_alignment);
            }
        }
    }
}

impl Widget for &Chart<'_> {
    fn render(self, area: Rect, buf: &mut Buffer) {
        let area = area.intersection(buf.area);
        if area.is_empty() {
            return;
        }
        buf.set_style(area, self.style);
        self.block.as_ref().render(area, buf);
        let chart_area = self.block.inner_if_some(area);
        let Some(layout) = self.layout(chart_area) else {
            return;
        };
        let g = layout.graph_area;
        let original = buf[(area.left(), area.top())].style();
        self.render_x_labels(buf, &layout, chart_area);
        self.render_y_labels(buf, &layout, chart_area);
        if let Some(y) = layout.axis_x {
            for x in g.left()..g.right() {
                buf[(x, y)]
                    .set_symbol(symbols::line::HORIZONTAL)
                    .set_style(self.x_axis.style);
            }
        }
        if let Some(x) = layout.axis_y {
            for y in g.top()..g.bottom() {
                buf[(x, y)]
                    .set_symbol(symbols::line::VERTICAL)
                    .set_style(self.y_axis.style);
            }
        }
        if let (Some(y), Some(x)) = (layout.axis_x, layout.axis_y) {
            buf[(x, y)]
                .set_symbol(symbols::line::BOTTOM_LEFT)
                .set_style(self.x_axis.style);
        }
        Canvas::default()
            .background_color(self.style.bg.unwrap_or(Color::Reset))
            .x_bounds(self.x_axis.bounds)
            .y_bounds(self.y_axis.bounds)
            .paint(|ctx| {
                for ds in &self.datasets {
                    ctx.marker(ds.marker);
                    let color = ds.style.fg.unwrap_or(Color::Reset);
                    if ds.graph_type == GraphType::Line {
                        ctx.draw(&Polyline { coords: ds.data, color });
                    } else {
                        ctx.draw(&Points { coords: ds.data, color });
                    }
                    match ds.graph_type {
                        GraphType::Bar => {
                            for &(x, y) in ds.data {
                                ctx.draw(&CanvasLine::new(x, 0.0, x, y, color));
                            }
                        }
                        GraphType::Area => {
                            for w in ds.data.windows(2) {
                                ctx.draw(&FilledLine::new(
                                    w[0].0, w[0].1, w[1].0, w[1].1, ds.fill_to_y, color,
                                ));
                            }
                        }
                        GraphType::Line | GraphType::Scatter => {}
                    }
                }
            })
            .render(g, buf);

        for (pos, title) in [
            (layout.title_x, self.x_axis.title.as_ref()),
            (layout.title_y, self.y_axis.title.as_ref()),
        ] {
            if let (Some(Position { x, y }), Some(title)) = (pos, title) {
                let width = g.right().saturating_sub(x).min(title.width() as u16);
                buf.set_style(Rect::new(x, y, width, 1), original);
                buf.set_line(x, y, title, width);
            }
        }
        if let Some(la) = layout.legend_area {
            buf.set_style(la, original);
            Block::bordered().render(la, buf);
            for (i, (name, style)) in self
                .datasets
                .iter()
                .filter_map(|d| Some((d.name.as_ref()?, d.style())))
                .enumerate()
            {
                name.clone()
                    .patch_style(style)
                    .render(Rect::new(la.x + 1, la.y + 1 + i as u16, la.width - 2, 1), buf);
            }
        }
    }
}
