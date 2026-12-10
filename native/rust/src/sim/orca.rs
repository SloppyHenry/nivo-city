//! Optimal reciprocal collision avoidance (ORCA, after van den Berg et al.): every
//! neighbour forbids a half-plane of velocities that would hit it within `tau`
//! seconds; each side takes its share of the avoiding. A small linear program then
//! finds the allowed velocity closest to the preferred one.

const EPS: f32 = 1e-5;

/// Allowed velocities lie to the left of `dir` through `point`.
#[derive(Clone, Copy, Debug)]
pub struct Line {
    pub point: [f32; 2],
    pub dir: [f32; 2],
}

fn dot(a: [f32; 2], b: [f32; 2]) -> f32 {
    a[0] * b[0] + a[1] * b[1]
}

fn det(a: [f32; 2], b: [f32; 2]) -> f32 {
    a[0] * b[1] - a[1] * b[0]
}

fn sub(a: [f32; 2], b: [f32; 2]) -> [f32; 2] {
    [a[0] - b[0], a[1] - b[1]]
}

fn add(a: [f32; 2], b: [f32; 2]) -> [f32; 2] {
    [a[0] + b[0], a[1] + b[1]]
}

fn mul(a: [f32; 2], k: f32) -> [f32; 2] {
    [a[0] * k, a[1] * k]
}

fn unit(a: [f32; 2]) -> [f32; 2] {
    let l = dot(a, a).sqrt();
    if l > EPS { mul(a, 1.0 / l) } else { [0.0, 0.0] }
}

/// Half-plane `dot(v, n) <= limit` (n of length 1), e.g. the edge of the sidewalk.
pub fn limit(n: [f32; 2], limit: f32) -> Line {
    Line {
        point: mul(n, limit),
        dir: [-n[1], n[0]],
    }
}

/// ORCA line against one neighbour at `rel` (neighbour minus me) with velocities
/// `mine` and `theirs`; `radius` both together, `share` of the avoiding taken by me.
pub fn line(
    rel: [f32; 2],
    mine: [f32; 2],
    theirs: [f32; 2],
    radius: f32,
    tau: f32,
    dt: f32,
    share: f32,
) -> Line {
    let rel_vel = sub(mine, theirs);
    let dist_sq = dot(rel, rel);
    let r_sq = radius * radius;
    let (dir, u);
    if dist_sq > r_sq {
        let w = sub(rel_vel, mul(rel, 1.0 / tau));
        let w_sq = dot(w, w);
        let d1 = dot(w, rel);
        if d1 < 0.0 && d1 * d1 > r_sq * w_sq {
            // Closest to the cut-off circle.
            let w_len = w_sq.sqrt();
            let uw = mul(w, 1.0 / w_len.max(EPS));
            dir = [uw[1], -uw[0]];
            u = mul(uw, radius / tau - w_len);
        } else {
            // Closest to one of the legs of the cone.
            let leg = (dist_sq - r_sq).sqrt();
            dir = if det(rel, w) > 0.0 {
                mul(
                    [
                        rel[0] * leg - rel[1] * radius,
                        rel[0] * radius + rel[1] * leg,
                    ],
                    1.0 / dist_sq,
                )
            } else {
                mul(
                    [
                        rel[0] * leg + rel[1] * radius,
                        -rel[0] * radius + rel[1] * leg,
                    ],
                    -1.0 / dist_sq,
                )
            };
            u = sub(mul(dir, dot(rel_vel, dir)), rel_vel);
        }
    } else {
        // Already overlapping: get apart within this step.
        let w = sub(rel_vel, mul(rel, 1.0 / dt));
        let w_len = dot(w, w).sqrt();
        let uw = mul(w, 1.0 / w_len.max(EPS));
        dir = [uw[1], -uw[0]];
        u = mul(uw, radius / dt - w_len);
    }
    Line {
        point: add(mine, mul(u, share)),
        dir,
    }
}

/// Velocity within `max_speed` that keeps all lines and is closest to `pref`. The first
/// `hard` lines (sidewalk edges, no walking back) are never given up; if the others
/// cannot all be kept, the one broken least is chosen.
pub fn solve(lines: &[Line], hard: usize, max_speed: f32, pref: [f32; 2]) -> [f32; 2] {
    let mut out = pref;
    let failed = program2(lines, max_speed, pref, false, &mut out);
    if failed < lines.len() {
        program3(lines, hard, failed, max_speed, &mut out);
    }
    out
}

fn program1(
    lines: &[Line],
    i: usize,
    radius: f32,
    opt: [f32; 2],
    along: bool,
    out: &mut [f32; 2],
) -> bool {
    let l = lines[i];
    let d = dot(l.point, l.dir);
    let disc = d * d + radius * radius - dot(l.point, l.point);
    if disc < 0.0 {
        return false;
    }
    let s = disc.sqrt();
    let (mut t_left, mut t_right) = (-d - s, -d + s);
    for o in &lines[..i] {
        let denom = det(l.dir, o.dir);
        let numer = det(o.dir, sub(l.point, o.point));
        if denom.abs() <= EPS {
            if numer < 0.0 {
                return false;
            }
            continue;
        }
        let t = numer / denom;
        if denom >= 0.0 {
            t_right = t_right.min(t);
        } else {
            t_left = t_left.max(t);
        }
        if t_left > t_right {
            return false;
        }
    }
    let t = if along {
        if dot(opt, l.dir) > 0.0 {
            t_right
        } else {
            t_left
        }
    } else {
        dot(l.dir, sub(opt, l.point)).clamp(t_left, t_right)
    };
    *out = add(l.point, mul(l.dir, t));
    true
}

fn program2(lines: &[Line], radius: f32, opt: [f32; 2], along: bool, out: &mut [f32; 2]) -> usize {
    *out = if along {
        mul(opt, radius)
    } else if dot(opt, opt) > radius * radius {
        mul(unit(opt), radius)
    } else {
        opt
    };
    for (i, l) in lines.iter().enumerate() {
        if det(l.dir, sub(l.point, *out)) > 0.0 {
            let keep = *out;
            if !program1(lines, i, radius, opt, along, out) {
                *out = keep;
                return i;
            }
        }
    }
    lines.len()
}

fn program3(lines: &[Line], hard: usize, begin: usize, radius: f32, out: &mut [f32; 2]) {
    let mut worst = 0.0;
    for i in begin..lines.len() {
        let l = lines[i];
        if det(l.dir, sub(l.point, *out)) <= worst {
            continue;
        }
        let mut proj: Vec<Line> = lines[..hard.min(i)].to_vec();
        for o in &lines[hard.min(i)..i] {
            let denom = det(l.dir, o.dir);
            let point = if denom.abs() <= EPS {
                if dot(l.dir, o.dir) > 0.0 {
                    continue;
                }
                mul(add(l.point, o.point), 0.5)
            } else {
                add(
                    l.point,
                    mul(l.dir, det(o.dir, sub(l.point, o.point)) / denom),
                )
            };
            proj.push(Line {
                point,
                dir: unit(sub(o.dir, l.dir)),
            });
        }
        let keep = *out;
        if program2(&proj, radius, [-l.dir[1], l.dir[0]], true, out) < proj.len() {
            *out = keep;
        }
        worst = det(l.dir, sub(l.point, *out));
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn free_way_keeps_preferred_velocity() {
        assert_eq!(solve(&[], 0, 1.5, [0.0, 1.2]), [0.0, 1.2]);
    }

    #[test]
    fn head_on_both_turn_aside() {
        // Two people 3 m apart walking at each other.
        let a = line([0.0, 3.0], [0.0, 1.2], [0.0, -1.2], 0.6, 2.0, 0.016, 0.5);
        let v = solve(&[a], 0, 1.5, [0.05, 1.2]);
        assert!(v[0].abs() > 0.1, "{v:?}");
    }

    #[test]
    fn hard_limit_is_kept() {
        let edge = limit([1.0, 0.0], 0.0);
        let v = solve(&[edge], 1, 1.5, [1.0, 1.0]);
        assert!(v[0] <= 1e-4, "{v:?}");
    }
}
