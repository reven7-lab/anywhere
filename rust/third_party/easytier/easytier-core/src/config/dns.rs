use easytier_proto::core_config::DnsConfigRaw;

pub fn compile_dns(config: &DnsConfigRaw) -> anyhow::Result<()> {
    let has_zones = config
        .zone
        .as_ref()
        .is_some_and(|zones| !zones.items.is_empty());
    if config.domain.is_none() && !has_zones {
        return Ok(());
    }
    anyhow::bail!("custom DNS configuration is disabled in this trimmed build")
}
