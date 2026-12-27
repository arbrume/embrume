//! Every main island has its special place, in several worlds.
use embrume_world::grid::{Grid, cell_of};
use embrume_world::islands::MAINS;
use embrume_world::land::Land;
use embrume_world::sites::{LEVEL, Site, Ways, room};

fn check(h: &Grid, all: &[Site], seed: u32) {
    let ids: Vec<&str> = all.iter().map(|s| s.id.as_str()).collect();
    assert_eq!(ids, MAINS.map(|m| m.id), "seed {seed}");
    let ways = Ways::new(h);
    for s in all {
        let name = format!("seed {seed}, {}", s.id);
        let at = [s.place[0], s.place[2]];
        let (beach, way) = ways.to(at[0], at[1]).unwrap_or_else(|| panic!("{name}: no way there"));
        assert!((0.3..3.0).contains(&s.beach[1]) && way < 6000.0, "{name}: landing {:?}, {way} m", s.beach);
        assert!((beach[0] - s.beach[0]).hypot(beach[1] - s.beach[2]) < 2000.0, "{name}");
        assert!((s.toward[0].hypot(s.toward[1]) - 1.0).abs() < 1e-3, "{name}");
        if s.form == "cave" {
            assert!(room(h, at, s.toward).is_some(), "{name}: no room for the hall");
            assert!(Ways::share(h, at, 2500.0) > 0.7, "{name}: cut off from its island");
            for d in [4.0, 10.0, 16.0, 22.0] {
                let y = h.sample(at[0] + d * s.toward[0], at[1] + d * s.toward[1]);
                assert!((y - s.place[1]).abs() < 1.2, "{name}: {y} at {d} m before {}", s.place[1]);
            }
            continue;
        }
        let boat = [s.mark[0] + 2500.0 * s.toward[0], s.mark[2] + 2500.0 * s.toward[1]];
        assert!(h.sample(boat[0], boat[1]) < -1.0, "{name}: no water where it should show");
        for k in 0..121 {
            let (dx, dz) = ((k % 11 - 5) as f32 * 0.2 * LEVEL, (k / 11 - 5) as f32 * 0.2 * LEVEL);
            let y = h.sample(at[0] + dx, at[1] + dz);
            assert!((y - s.place[1]).abs() < 0.5, "{name}: {y} instead of {}", s.place[1]);
        }
    }
}

/// The first beach lies among cliffs, by water for a boat, and one can walk from it to the cave.
fn begins(h: &Grid, land: &Land, seed: u32) {
    let cliffs = land.cliffs.as_ref().unwrap_or_else(|| panic!("seed {seed}: no cliffs"));
    let s = cliffs.start.unwrap_or_else(|| panic!("seed {seed}: no first beach"));
    let around = |r: f32| (0..24).map(move |k| r * (k as f32 * std::f32::consts::TAU / 24.0).cos()).zip((0..24).map(move |k| r * (k as f32 * std::f32::consts::TAU / 24.0).sin()));
    let on = |(x, z): (f32, f32)| h.sample(s[0] + x, s[2] + z);
    assert!((1.0..2.2).contains(&on((0.0, 0.0))), "seed {seed}: {s:?}");
    assert!(around(32.0).any(|p| on(p) < -1.0), "seed {seed}: no water at {s:?}");
    let walls = [60.0, 100.0, 140.0].into_iter().flat_map(around).filter(|p| on(*p) > 14.0).count();
    assert!(walls > 10, "seed {seed}: high ground on {walls} of 72 sides of {s:?}");
    let cave = &land.sites[0];
    assert!(Ways::walked(h, [s[0], s[2]], 0.0)[cell_of(cave.place[0], cave.place[2], 4096)], "seed {seed}: no way from {s:?} to {:?}", cave.place);
    // Where the land drops from 12 m to the sea within two samples.
    let steep = (0..h.v.len()).filter(|k| h.v[*k] > 12.0 && k / h.n + 2 < h.rows() && h.v[k + 2 * h.n] < 0.0).count();
    assert!(steep > 60, "seed {seed}: {steep} cliffs");
}

fn make(seed: u32) {
    let land = Land::new(seed).unwrap();
    check(&land.heights, &land.sites, seed);
    begins(&land.heights, &land, seed);
}

/// Each world takes minutes: the other seeds run with `--include-ignored`, side by side.
#[test]
fn every_main_island_has_a_place_that_can_be_reached() {
    make(21);
}

macro_rules! more {
    ($($name:ident $seed:literal)*) => {$(
        #[test]
        #[ignore = "takes minutes"]
        fn $name() {
            make($seed);
        }
    )*};
}
more! { in_world_1 1 in_world_2 2 in_world_3 3 in_world_4 4 }
