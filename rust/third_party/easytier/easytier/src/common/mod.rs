pub mod config;
pub mod constants;
pub mod dns;
pub mod error;
pub mod global_ctx;
pub mod netns;
pub mod network;
pub mod stun;

pub fn shrink_dashmap<K: Eq + std::hash::Hash, V>(
    map: &dashmap::DashMap<K, V>,
    threshold: Option<usize>,
) {
    let threshold = threshold.unwrap_or(16);
    if map.capacity() - map.len() > threshold {
        map.shrink_to_fit();
    }
}
