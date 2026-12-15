# Codex manifest schema

This schema starts from the [SchemaStore Codex Plugin Manifest][upstream] and retains its
[Apache 2.0 license](LICENSE-APACHE-2.0). Devantler Tech added format checks for the
support URL and dark-theme brand color defined in the [OpenAI manifest reference][reference].
Shared HTTPS fields require a host and reject credentials, as described in the
[submission rules][rules]. The schema retains the upstream required fields and rejects
unknown properties.

The v8r catalog applies this schema to Codex plugin manifests. MegaLinter also validates the
packaged manifests against the local schema before the full pass so a missing schema fails the
check. Update both references if the schema moves.

[upstream]: https://github.com/SchemaStore/schemastore/blob/6180e5970318acffc263dd337a39c84e42e027e2/src/schemas/json/codex-plugin-manifest.json
[reference]: https://developers.openai.com/plugins/deploy/submission#listing-metadata
[rules]: https://developers.openai.com/plugins/deploy/submission-errors
