//! Binär-Heap wie `MinHeap` (src/world/traffic/lanes/min_heap.gd): Schlüssel f32, gleiche Tausch-Regeln,
//! damit Dijkstra bei Gleichstand dieselbe Reihenfolge nimmt.

#[derive(Default)]
pub struct MinHeap {
    keys: Vec<f32>,
    vals: Vec<i32>,
}

impl MinHeap {
    pub fn is_empty(&self) -> bool {
        self.keys.is_empty()
    }

    pub fn push(&mut self, key: f64, val: i32) {
        self.keys.push(key as f32);
        self.vals.push(val);
        let mut i = self.keys.len() - 1;
        while i > 0 {
            let parent = (i - 1) / 2;
            if self.keys[parent] <= self.keys[i] {
                break;
            }
            self.swap(i, parent);
            i = parent;
        }
    }

    pub fn pop(&mut self) -> (f32, i32) {
        let out = (self.keys[0], self.vals[0]);
        let last = self.keys.len() - 1;
        self.swap(0, last);
        self.keys.truncate(last);
        self.vals.truncate(last);
        let mut i = 0;
        loop {
            let l = 2 * i + 1;
            let r = l + 1;
            let mut m = i;
            if l < last && self.keys[l] < self.keys[m] {
                m = l;
            }
            if r < last && self.keys[r] < self.keys[m] {
                m = r;
            }
            if m == i {
                break;
            }
            self.swap(i, m);
            i = m;
        }
        out
    }

    fn swap(&mut self, a: usize, b: usize) {
        self.keys.swap(a, b);
        self.vals.swap(a, b);
    }
}
