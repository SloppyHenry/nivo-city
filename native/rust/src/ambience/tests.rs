use super::events::Event;
use super::node::{Shape, build_grid};
use super::*;

fn rect(x0: f32, z0: f32, x1: f32, z1: f32) -> Vec<(f32, f32)> {
    vec![(x0, z0), (x1, z0), (x1, z1), (x0, z1)]
}

/// Downtown in the west, park in the east, border at x = 0; a river at z = 300.
fn city() -> SoundGrid {
    build_grid(&[
        Shape::Area(
            rect(-400.0, -200.0, 0.0, 200.0),
            Kind::from_name("TÜRMEVIERTEL"),
        ),
        Shape::Area(
            rect(0.0, -200.0, 400.0, 200.0),
            Kind::from_name("STADTPARK"),
        ),
        Shape::WaterLine(vec![(-400.0, 300.0), (400.0, 300.0)], 20.0),
    ])
}

fn ctx(hours: f32) -> Context {
    Context {
        hours,
        rain: 0.0,
        snow: 0.0,
        season: Season::Summer,
        place: Place::Outside,
    }
}

fn gains_at(g: &SoundGrid, x: f32, z: f32, c: &Context) -> Gains {
    target_gains(&g.sample(x, z, 70.0), c)
}

#[test]
fn names_map_to_kinds() {
    assert_eq!(Kind::from_name("TÜRMEVIERTEL"), Kind::Downtown);
    assert_eq!(Kind::from_name("BAHNHOFSVIERTEL"), Kind::Downtown);
    assert_eq!(Kind::from_name("KULTURMEILE"), Kind::Culture);
    assert_eq!(Kind::from_name("INDUSTRIE_OST"), Kind::Industry);
    assert_eq!(Kind::from_name("FLUGHAFEN"), Kind::Industry);
    assert_eq!(Kind::from_name("STADTPARK"), Kind::Park);
    assert_eq!(Kind::from_name("VELAHAFEN"), Kind::Harbor);
    assert_eq!(Kind::from_name("SLUMS"), Kind::Residential);
    assert_eq!(Kind::from_name("Mein Industriepark"), Kind::Industry);
    assert_eq!(Kind::from_name(""), Kind::Outskirts);
}

#[test]
fn districts_sound_different() {
    let g = city();
    let night = ctx(23.0);
    let down = gains_at(&g, -300.0, 0.0, &night);
    let park = gains_at(&g, 300.0, 0.0, &night);
    assert!(down[Layer::Traffic as usize] > 0.2 && down[Layer::Crickets as usize] < 0.01);
    assert!(park[Layer::Crickets as usize] > 0.4 && park[Layer::Traffic as usize] < 0.1);
    let river = gains_at(&g, -300.0, 290.0, &night);
    assert!(river[Layer::Water as usize] > 0.3, "{river:?}");
    assert!(down[Layer::Water as usize] < 0.01);
}

#[test]
fn border_blends_smoothly() {
    let g = city();
    let c = ctx(23.0);
    let mut last = gains_at(&g, -150.0, 0.0, &c)[Layer::Crickets as usize];
    let mut x = -150.0;
    while x <= 150.0 {
        let v = gains_at(&g, x, 0.0, &c)[Layer::Crickets as usize];
        // 5 m step never changes a layer by more than a few percent.
        assert!((v - last).abs() < 0.05, "jump at x={x}: {last} -> {v}");
        assert!(v + 1e-4 >= last, "crickets grow towards the park");
        last = v;
        x += 5.0;
    }
}

#[test]
fn never_louder_than_the_old_loop() {
    let g = city();
    for h in [0.0, 6.0, 12.0, 21.0] {
        for (x, z) in [
            (-300.0, 0.0),
            (0.0, 0.0),
            (300.0, 0.0),
            (0.0, 300.0),
            (2000.0, 2000.0),
        ] {
            let p: f32 = gains_at(&g, x, z, &ctx(h)).iter().map(|v| v * v).sum();
            assert!(p <= 1.0001, "power {p} at {x},{z} {h} h");
            assert!(p > 0.05, "never silent outside");
        }
    }
}

#[test]
fn clock_weather_and_place() {
    let g = city();
    let park = |c: &Context| gains_at(&g, 300.0, 0.0, c);
    let night = park(&ctx(23.0));
    let dawn = park(&ctx(5.5));
    assert!(dawn[Layer::Birds as usize] > night[Layer::Birds as usize] + 0.3);
    let rain = park(&Context {
        rain: 1.0,
        ..ctx(23.0)
    });
    assert!(rain[Layer::Crickets as usize] < 0.01);
    let winter = park(&Context {
        season: Season::Winter,
        ..ctx(23.0)
    });
    assert!(winter[Layer::Crickets as usize] < 0.01);
    let inside = park(&Context {
        place: Place::Indoors,
        ..ctx(23.0)
    });
    for l in 0..LAYERS {
        assert!(inside[l] <= night[l] * 0.25 + 1e-4);
    }
    let down = |h: f32| gains_at(&g, -300.0, 0.0, &ctx(h))[Layer::Traffic as usize];
    assert!(down(3.0) < down(12.0) * 0.6, "less traffic deep at night");
}

#[test]
fn fader_limits_rate_and_ignores_jitter() {
    let mut f = Fader::default();
    let mut a = [0.0; LAYERS];
    a[0] = 0.5;
    f.step(&a, 0.25, false);
    let mut b = a;
    b[0] = 0.52; // inside the dead band
    assert_eq!(f.step(&b, 0.25, false)[0], 0.5);
    b[0] = 1.0;
    let after = f.step(&b, 0.25, false)[0];
    assert!((after - (0.5 + fader::RATE * 0.25)).abs() < 1e-5);
    // Place change (door): fast but still a fade.
    let fast = f.step(&a, 0.1, true)[0];
    assert!(fast < after && fast >= 0.5);
}

#[test]
fn events_follow_surroundings() {
    let g = city();
    let mut clock = EventClock::default();
    let park = g.sample(300.0, 0.0, 70.0);
    let c = ctx(23.0);
    // Cooldown first, then a low roll triggers an owl or a dog in the park at night.
    assert_eq!(clock.pick(&park, &c, 0.0, 1.0), None);
    let e = clock.pick(&park, &c, 0.0, 30.0);
    assert_eq!(e, Some(Event::Owl));
    assert_eq!(
        clock.pick(&park, &c, 0.0, 1.0),
        None,
        "cooldown after an event"
    );
    let w = events::weights(&park, &Context { rain: 1.0, ..c });
    assert_eq!(w[Event::Owl as usize], 0.0, "no owls in the rain");
    let mut quiet = EventClock::default();
    assert_eq!(
        quiet.pick(&park, &c, 0.999, 30.0),
        None,
        "high roll: nothing"
    );
}

#[test]
fn voices_stay_on_their_cars() {
    let pos = [
        (10.0, 0.0),
        (20.0, 0.0),
        (30.0, 0.0),
        (500.0, 0.0),
        (5.0, 0.0),
    ];
    let speed = [5.0, 5.0, 5.0, 5.0, 0.0];
    let v = assign_voices(&[-1, -1], &pos, &speed, (0.0, 0.0), 60.0);
    assert_eq!(
        v,
        vec![0, 1],
        "nearest moving cars, the parked one stays silent"
    );
    // Car 2 comes a little closer than car 1: car 1 keeps its voice (slack).
    let pos2 = [
        (10.0, 0.0),
        (20.0, 0.0),
        (19.0, 0.0),
        (500.0, 0.0),
        (5.0, 0.0),
    ];
    assert_eq!(
        assign_voices(&v, &pos2, &speed, (0.0, 0.0), 60.0),
        vec![0, 1]
    );
    // Out of reach: the slot frees up.
    let far = [
        (10.0, 0.0),
        (90.0, 0.0),
        (20.0, 0.0),
        (500.0, 0.0),
        (5.0, 0.0),
    ];
    assert_eq!(
        assign_voices(&v, &far, &speed, (0.0, 0.0), 60.0),
        vec![0, 2]
    );
}

#[test]
fn map_without_areas_is_downtown() {
    let g = build_grid(&[]);
    let s = g.sample(0.0, 0.0, 70.0);
    assert!(s.kinds[Kind::Downtown as usize] > 0.99);
}
