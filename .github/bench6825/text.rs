#[test]
fn compare_6825_layout() {
    use std::hint::black_box;
    let scenario = std::env::var("PROBE_CASE").unwrap();
    let mut engine = DWriteTextEngine::new(ui_family());
    let mut held = Vec::new();
    let mut samples = vec![("ascii", "Order 123456 / $42.80")];
    if scenario != "isolated" {
        samples.insert(0, ("color", "Today ⚽ 18:30"));
        samples.insert(0, ("explicit", "Today ⚽ 18:30"));
    }
    samples.extend([
        ("short", "Today 8 18:30"),
        ("letters", "abcdefghijklmnopqrstu"),
        ("ui", "Order 123456 / $42.80"),
        ("repeat", "Order 123456 / $42.80"),
    ]);
    for (name, sample) in samples {
        if name == "ascii" {
            if scenario == "fresh" {
                engine = DWriteTextEngine::new(ui_family());
            }
            if scenario == "release" {
                // RELEASE_PRESENTATION
            }
            if scenario == "hold" {
                for list in ["Segoe UI Symbol, Segoe UI Emoji","Segoe UI Emoji"] {
                    held.push(PresentationStack::new(engine.system.as_ref().unwrap(), None,
                        &engine.ui_family, Some(list), 400, false));
                }
            }
        }
        let family = Some(match name {
            "explicit" => "Segoe UI Symbol, Segoe UI Emoji",
            "ui" => "Segoe UI",
            "color" => "Segoe UI Emoji",
            _ => "Segoe UI Symbol",
        });
        let style = ResolvedTextStyle {
            font_family: family.map(FontFamily::new),
            font_size: px(16.0),
            ..Default::default()
        };
        let mut text = AttributedText::default();
        text.push(sample, style);
        let font = nsh_core::canvas::CanvasFont {
            family: family.map(Arc::from),
            size: px(16.0),
            ..Default::default()
        };
        let resolved = resolve_family(family, 400, false);
        let prepared = engine.prepare(&text);
        let size = engine.measure(&prepared, None);
        let layout = engine.layout(&prepared, size);
        let win = layout.downcast::<WinLayout>().unwrap();
        let glyphs: Vec<_> = win.runs.iter().flat_map(|r| &r.glyphs).collect();
        let layers: usize = win.runs.iter().filter_map(|r|r.layers.as_ref()).map(|l|l.len()).sum();
        let canvas = crate::canvas::metrics_6825_canvas(sample, &font, &resolved);
        eprintln!("OUTPUT {name} {size:?} {glyphs:?} {layers} {canvas:?}");
        for mode in ["text", "canvas"] {
            let measure = || {
                if mode == "text" {
                    let prepared = engine.prepare(black_box(&text));
                    let size = engine.measure(&prepared, None);
                    black_box(engine.layout(&prepared, size));
                } else {
                    crate::canvas::measure_6510_canvas(black_box(sample), &font, &resolved);
                }
            };
            for _ in 0..100 { measure(); }
            let start = std::time::Instant::now();
            for _ in 0..3000 { measure(); }
            eprintln!("SAMPLE {name} {mode} {:.4}", start.elapsed().as_secs_f64() * 1e6 / 3000.0);
        }
        if name == "repeat" {
            let units: Vec<_> = sample.encode_utf16().collect();
            assert!(next_presentation(&units, 0).is_none());
            let start = Instant::now();
            for _ in 0..100_000 { black_box(next_presentation(black_box(&units), 0)); }
            eprintln!("PROBE scan {:.2}", start.elapsed().as_secs_f64()*1e4);

            let mut times = [0u128;4];
            for _ in 0..5000 {
                let t0 = Instant::now();
                let p = engine.prepare(black_box(&text));
                let t1 = Instant::now();
                let s = engine.measure(&p, None);
                let t2 = Instant::now();
                let result = engine.layout(&p, s);
                let t3 = Instant::now();
                drop(black_box((result,p)));
                let t4 = Instant::now();
                for (sum, duration) in times.iter_mut().zip([t1-t0,t2-t1,t3-t2,t4-t3]) {
                    *sum += duration.as_nanos();
                }
            }
            for (name, total) in ["prepare","measure","layout","drop"].into_iter().zip(times) {
                eprintln!("PROBE text_{name} {:.2}", total as f64/5000.0);
            }
            crate::canvas::profile_ascii(sample, &font, &resolved);
        }
    }
    black_box(held);
}
