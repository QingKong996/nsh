#[cfg(test)]
pub(crate) fn measure_6510_canvas(text: &str, font: &CanvasFont, family: &crate::text::ResolvedFamily) {
    std::hint::black_box(make_layout(text, font, family).unwrap());
}
#[cfg(test)]
pub(crate) fn metrics_6825_canvas(text: &str, font: &CanvasFont, family: &crate::text::ResolvedFamily) -> (f64,f64,f64) {
    let entry = make_layout(text, font, family).unwrap();
    (entry.width,entry.ascent,entry.height)
}