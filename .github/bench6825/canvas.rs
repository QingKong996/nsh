#[cfg(test)]
pub(crate) fn measure_6510_canvas(text: &str, font: &CanvasFont, family: &crate::text::ResolvedFamily) {
    std::hint::black_box(make_layout(text, font, family).unwrap());
}
