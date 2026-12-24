//! The cars of [`TrafficSim`] one by one: adding and removing them, and where each one is.

use super::car_damage::Damage;
use super::driver::Driver;
use super::follow::Follow;
use super::lanes::LaneNet;
use super::traffic::TrafficSim;

impl TrafficSim {
    /// Oncoming turns at lights exclude each other as well ([`super::turns`]).
    pub fn gate_oncoming(&mut self) {
        for (link, hits) in super::turns::oncoming(&self.net) {
            self.gate.conflicts.entry(link).or_insert(hits);
        }
    }

    /// Adds a finished car.
    pub(super) fn push_car(&mut self, d: Driver, f: Follow) {
        self.follow.push(f);
        self.drivers.push(d);
        self.moved.push(true);
        self.wrecks.push(None);
        self.damage.push(Damage::default());
        self.builds.push(Default::default());
    }

    /// Removes car `i` (a player takes it over); frees its turn path.
    pub fn remove(&mut self, i: usize) {
        let mut d = self.drivers.remove(i);
        d.release_gate(&mut self.gate);
        self.moved.remove(i);
        self.follow.remove(i);
        self.wrecks.remove(i);
        self.damage.remove(i);
        if i < self.signals.len() {
            self.signals.remove(i);
        }
        self.builds.remove(i);
    }

    /// Centre per car as driven, or where a wreck lies.
    pub(super) fn positions(&self, net: &LaneNet) -> Vec<[f32; 2]> {
        (self.drivers.iter().enumerate())
            .map(|(i, d)| match self.off_lane(i) {
                true => self.pose(i).at,
                false => d.position(net),
            })
            .collect()
    }

    /// Lane heading per car, or the body's of one between bay and lane.
    pub(super) fn headings(&self, net: &LaneNet) -> Vec<[f32; 2]> {
        (self.drivers.iter().zip(&self.follow))
            .map(|(d, f)| match self.stations.holds(d.id) {
                true => f.heading(),
                false => d.heading(net),
            })
            .collect()
    }

    /// Knocked off its lane, or between bay and lane.
    pub(super) fn off_lane(&self, i: usize) -> bool {
        self.wrecks[i].is_some() || self.stations.holds(self.drivers[i].id)
    }
}
