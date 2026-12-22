//! Tests of [`super`] (crowd_dogs.rs).

use super::*;

/// Two curious dogs whose owners meet sniff each other; the owners step aside and
/// stand facing each other, then walk on.
#[test]
fn owners_step_aside_while_dogs_sniff() {
    use super::super::crowd::Graph;
    use super::super::rng::GodotRng;
    let graph = Graph {
        nodes: (0..5).map(|k| [0.0, k as f32 * 15.0]).collect(),
        neighbors: (0..5i32)
            .map(|k| {
                [k - 1, k + 1]
                    .into_iter()
                    .filter(|n| (0..5).contains(n))
                    .collect()
            })
            .collect(),
        ..Default::default()
    };
    let mut c = Crowd::new(graph, GodotRng::new(5));
    let ids: Vec<i64> = (0..400)
        .filter(|&id| crowd_traits::dog(id) == DogKind::Curious)
        .take(2)
        .collect();
    for (k, &id) in ids.iter().enumerate() {
        c.add(id, 1.3, if k == 0 { 1 } else { 3 });
        c.walkers[k].dog = Some(Dog::new());
    }
    let (mut sniffed, mut aside) = (0, 0);
    for _ in 0..60 * 40 {
        c.step(1.0 / 60.0, &[0, 0]);
        let both = (0..2).all(|k| busy(&c, k));
        sniffed += both as usize;
        aside += (both && c.walkers[0].stop.is_some() && c.walkers[1].stop.is_some()) as usize;
    }
    assert!(sniffed > 60, "dogs never sniffed ({sniffed})");
    assert!(aside > 30, "owners did not step aside ({aside})");
}

#[test]
fn nearest_post_in_range() {
    let posts = Posts::new(vec![[0.0, 0.0], [5.0, 0.0], [1.5, 0.0]]);
    assert_eq!(posts.near([1.0, 0.0], 2.0), 2);
    assert_eq!(posts.near([20.0, 0.0], 2.0), -1);
}
