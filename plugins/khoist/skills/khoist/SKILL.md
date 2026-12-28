---
description: Use KHoist to describe, check, publish, find and combine data products on Kubernetes. Triggers on requests to describe or publish a dataset or data API as a data product, write or fix a DataProduct manifest, run product-check, install or upgrade the KHoist controller, use its registry, or find out why a data product is not ready.
metadata:
    github-path: skills/khoist
    github-ref: refs/tags/v11.7.0
    github-repo: https://github.com/devantler-tech/khoist
    github-repo-id: "1350892700"
    github-tree-sha: 7e824c03e2c4405bed652d5bba48f5ff7b825ab3
name: khoist
---
# KHoist

KHoist lets a team describe its data products as Kubernetes resources, and gives everyone one place to find them. A **data product** is a dataset or data service that a team publishes for others to use. Its description says who owns it, how to query it and what it depends on. A controller checks the dependencies and reports whether the product is ready. A read-only registry lists every product.

User guides: <https://khoist.devantler.tech>. They are the source of truth. The examples here are complete. Read the linked guide before you go further than an example. The API is `v1alpha1` and can still change, so never fill in a field from memory.

## Does it fit?

**Yes**, when a team already runs an API over its data and wants others to find it, or when products build on each other and somebody has to see which one is broken.

**No**, when the user wants KHoist to store, copy, transform or serve data, create a database, control who may read the data, or show dashboards. It handles descriptions only. The team keeps running its API, and gives access to it. Say so before you start.

## From nothing to a checked description

This needs [Go](https://go.dev/dl/), and no cluster or account. A recent Go fetches the version that KHoist needs.

1. Ask the user for the product's name, owner and version, the HTTPS address of its API, and the HTTPS address of that API's description, for example an OpenAPI document. Never invent the address of an API.
2. Write `product.yaml`:

    ```yaml
    apiVersion: data.devantler.tech/v1alpha1
    kind: DataProduct
    metadata:
      name: harbour-observations
      namespace: products
    spec:
      id: https://products.example.com/harbour
      name: Harbour observations
      description: Temperature and salinity observations published by the harbour team.
      version: v1.0.0
      owner:
        name: Harbour team
      outputs:
        - name: observations
          protocol: OpenAPI
          url: https://api.example.com/observations
          contractUrl: https://api.example.com/openapi.json
          mediaType: application/json
    ```

    - `spec.id` identifies the product, and nothing has to answer there. Suggest an HTTPS address on a domain the team owns, and let the user confirm it. Keep it, and the name of each output, for as long as others use the product.
    - `spec.version` is a `v` and three numbers: version 3.4 becomes `v3.4.0`.
    - Every address starts with `https://`. The check refuses `http://`.
    - `protocol` is the kind of API description that `contractUrl` leads to: `OpenAPI`, `AsyncAPI`, `GraphQL`, `DCAT` or `ArrowFlight`. `mediaType` is the format that the API answers in.
    - `metadata.namespace` is the Kubernetes namespace the product will live in. Products that use each other need the same one.
3. Check it. The first run builds the command, which takes a few minutes:

    ```bash
    PUBLISHER_PREFLIGHT_ENABLED=true go run github.com/devantler-tech/khoist/cmd/product-check@main --file product.yaml
    ```

`PUBLISHER_PREFLIGHT_ENABLED=true` switches the command on for this one run. It is off otherwise, and the setting changes nothing else.

`Validated 1 product(s)` means that the description is well formed. It doesn't mean that the API works or can be reached. When the check reports an error, add `--format json --report-version v2` to see the line and the field, correct it, and run the check again. If that names no field, look at the version first: a plain number like `3.4` hides the other mistakes.

When a product uses another one, check both in the same run, with one `--file` for each file. Alone, it is reported as incomplete. The check also lists `composition` as a required feature. You can ignore that unless an input asks for a certain version of the other product.

More: [check declarations](https://khoist.devantler.tech/guides/check-declarations/).

To see a product's API first, [try the example](https://khoist.devantler.tech/start/quickstart/).

## Publish

1. **Install the controller**, once per cluster: [installation](https://khoist.devantler.tech/start/installation/). If KHoist is already there, [upgrade it](https://khoist.devantler.tech/guides/upgrade/) instead.
2. **Publish the description:** `kubectl apply -f product.yaml`, or commit it when the cluster is managed with GitOps. The namespace has to exist.
3. **Find it:** `kubectl --namespace products get dataproduct harbour-observations`, or [open the registry](https://khoist.devantler.tech/start/installation/#open-the-registry-locally).

The check runs on the user's machine and doesn't stop anybody from publishing. Kubernetes itself refuses a description with a missing or malformed field. The registry lists every other product, also one that isn't ready, and shows that it isn't.

**To take a product back**, run `kubectl --namespace products delete dataproduct harbour-observations`, or remove its file when the cluster is managed with GitOps. The team's API and its data stay as they are. Products that use it stay in the registry, but stop being ready with the reason `DependencyNotFound`. Look for them first, tell the user which they are, and ask before you delete.

More: [publish an API](https://khoist.devantler.tech/guides/publish-an-api/) and [use a product in an application](https://khoist.devantler.tech/guides/consume-a-product/).

## Combine products

A product names the outputs it uses. They must be in the same namespace:

```yaml
spec:
  inputs:
    - name: harbour
      productRef:
        name: harbour-observations
        output: observations
```

The product is ready only when the products it uses are. An input can also ask for a certain version, which needs the controller's `composition` feature. KHoist doesn't move the data between them: the team's own service does that. More: [compose products](https://khoist.devantler.tech/guides/compose-products/).

## When a product isn't ready

Run `kubectl --namespace products describe dataproduct harbour-observations`, and read the reason of each condition that isn't `True`. `Ready` sums up the others:

| Reason                           | What to do                                                                      |
|----------------------------------|---------------------------------------------------------------------------------|
| `DependencyNotFound`             | Publish the product it uses, or correct its name                                |
| `OutputNotFound`                 | Use the name of an output that the other product has                            |
| `DependencyNotReady`             | Look at the other product first                                                 |
| `CrossNamespaceDependencyDenied` | Put both products in the same namespace                                         |
| `ContractIncompatible`           | Compare the version and protocol it asks for with what the other product offers |
| `CompositionFeatureDisabled`     | Ask whoever runs the controller to switch on `composition.enabled`              |

Several checks are off until whoever runs the controller switches them on, and a product that asks for one stays not ready until then. More: [troubleshooting](https://khoist.devantler.tech/troubleshooting/) and [configuration](https://khoist.devantler.tech/reference/configuration/).

## Safety

- Never put a password, a token, a connection string or data in a description. Everybody who can open the registry can read it.
- Ask before you change a cluster, and name the cluster you will change.
- Never delete the `dataproducts.data.devantler.tech` CRD to solve a problem: it deletes every description in the cluster.
