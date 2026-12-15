# Codex manifest schema

This schema starts from the [SchemaStore Codex Plugin Manifest][upstream] and
retains its [Apache 2.0 license](LICENSE-APACHE-2.0). The
[OpenAI manifest reference][reference] defines support URLs, dark-theme branding
and empty capability arrays. The schema checks asset paths and listing text
against the [submission rules][rules]. Listing text rejects blank values,
control characters and Unicode line and paragraph separators. Long descriptions
allow line breaks. Shared HTTPS fields require a host and reject credentials.
Versions follow [Semantic Versioning][semver]. Unknown properties fail
validation.

The v8r catalog applies this schema to Codex plugin manifests. MegaLinter also
validates the packaged manifests against the local schema before the full pass
so a missing schema fails the check. Update both references if the schema moves.

[upstream]: https://github.com/SchemaStore/schemastore/blob/6180e5970318acffc263dd337a39c84e42e027e2/src/schemas/json/codex-plugin-manifest.json
[reference]: https://developers.openai.com/plugins/deploy/submission#listing-metadata
[rules]: https://developers.openai.com/plugins/deploy/submission-errors
[semver]: https://semver.org/
