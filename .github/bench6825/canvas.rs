#[cfg(test)]
pub(crate) fn measure_6510_canvas(text: &str, font: &CanvasFont, family: &crate::text::ResolvedFamily) {
    std::hint::black_box(make_layout(text, font, family).unwrap());
}
#[cfg(test)]
pub(crate) fn metrics_6825_canvas(text: &str, font: &CanvasFont, family: &crate::text::ResolvedFamily) -> (f64,f64,f64) {
    let entry = make_layout(text, font, family).unwrap();
    (entry.width,entry.ascent,entry.height)
}

#[cfg(test)]
pub(crate) fn profile_ascii(text: &str, font: &CanvasFont, family: &crate::text::ResolvedFamily) {
    use std::hint::black_box;
    use std::time::Instant;
    let mut parts = [0u128; 5];
    for _ in 0..5000 {
        let start = Instant::now();
        let (entry, t1, t2, t3, t4) = timed_ascii_layout(black_box(text), font, family).unwrap();
        drop(black_box(entry));
        let end = Instant::now();
        for (sum,duration) in parts.iter_mut().zip([t1-start,t2-t1,t3-t2,t4-t3,end-t4]) {
            *sum += duration.as_nanos();
        }
    }
    for (name,total) in ["format","create","metrics","lines","drop"].into_iter().zip(parts) {
        eprintln!("PROBE raw_{name} {:.2}", total as f64/5000.0);
    }
}
