#[test]
fn compare_6825_layout() {
    use std::hint::black_box;
    let engine = DWriteTextEngine::new(ui_family());
    let mut samples = [
        ("explicit", "Today ⚽ 18:30"),
        ("color", "Today ⚽ 18:30"),
        ("ascii", "Order 123456 / $42.80"),
        ("cjk", "这是一个普通的中文消息，订单已提交。"),
        ("mixed", "Hi 小明，订单已提交 😀 #42"),
        ("default", "Today ⚽ 18:30"),
        ("keycap", "Step 1️⃣ of 3"),
        ("many", "⚽⌚🃏🀄☝🏽"),
        ("vs15", "Today ⚠︎ 18:30"),
        ("zwj", "Hello ❤️‍🔥!"),
    ];
    if std::env::var("BENCH_ASCII_FIRST").as_deref() == Ok("1") {
        samples[..3].rotate_right(1);
    }
    for (name, sample) in samples {
        let family = Some(match name {
            "explicit" => "Segoe UI Symbol, Segoe UI Emoji",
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
    }
}