//! HeraMind extension: {{EXTENSION_DISPLAY_NAME}}

use std::sync::OnceLock;

use async_trait::async_trait;
use neomind_extension_sdk::{
    Extension, ExtensionCommand, ExtensionError, ExtensionMetadata, ExtensionMetricValue,
    MetricDataType, MetricDescriptor, ParamMetricValue, Result,
};
use serde_json::json;

struct StarterExtension;

impl StarterExtension {
    fn new() -> Self {
        Self
    }
}

#[async_trait]
impl Extension for StarterExtension {
    fn metadata(&self) -> &ExtensionMetadata {
        static METADATA: OnceLock<ExtensionMetadata> = OnceLock::new();
        METADATA.get_or_init(|| {
            ExtensionMetadata::new(
                env!("CARGO_PKG_NAME"),
                "{{EXTENSION_DISPLAY_NAME}}",
                env!("CARGO_PKG_VERSION"),
            )
            .with_description(env!("CARGO_PKG_DESCRIPTION"))
            .with_author(env!("CARGO_PKG_AUTHORS"))
            .with_license(env!("CARGO_PKG_LICENSE"))
        })
    }

    fn metrics(&self) -> Vec<MetricDescriptor> {
        vec![MetricDescriptor {
            name: "status".to_string(),
            display_name: "Status".to_string(),
            data_type: MetricDataType::String,
            unit: String::new(),
            min: None,
            max: None,
            required: false,
        }]
    }

    fn commands(&self) -> Vec<ExtensionCommand> {
        vec![ExtensionCommand::new("ping")
            .with_display_name("Ping")
            .with_description("Check if the extension is responsive")
            .sample(json!({}))]
    }

    async fn execute_command(
        &self,
        command: &str,
        _args: &serde_json::Value,
    ) -> Result<serde_json::Value> {
        match command {
            "ping" => Ok(json!({ "status": "ok" })),
            _ => Err(ExtensionError::CommandNotFound(command.to_string())),
        }
    }

    fn produce_metrics(&self) -> Result<Vec<ExtensionMetricValue>> {
        Ok(vec![ExtensionMetricValue {
            name: "status".to_string(),
            value: ParamMetricValue::String("running".to_string()),
            timestamp: chrono::Utc::now().timestamp_millis(),
        }])
    }

    fn as_any(&self) -> &dyn std::any::Any {
        self
    }
}

neomind_extension_sdk::neomind_export!(StarterExtension);

#[cfg(test)]
mod tests {
    use super::*;

    #[tokio::test]
    async fn ping_returns_ok() -> Result<()> {
        let output = StarterExtension::new()
            .execute_command("ping", &json!({}))
            .await?;
        assert_eq!(output, json!({ "status": "ok" }));
        Ok(())
    }
}
