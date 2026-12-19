#[test]
fn measure_6510_layout() {
    use std::hint::black_box;
    let engine = DWriteTextEngine::new(ui_family());
    for (name, sample) in [
        ("explicit", "Today ⚽ 18:30"),
        ("color", "Today ⚽ 18:30"),
        ("ascii", "Order 123456 / $42.80"),
        ("cjk", "这是一个普通的中文消息，订单已提交。"),
        ("mixed", "Hi 小明，订单已提交 😀 #42"),
        ("default", "Today ⚽ 18:30"),
        ("keycap", "Step 1️⃣ of 3"),
        ("zwj", "Hello ❤️‍🔥!"),
    ] {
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
