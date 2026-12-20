// Read the packaged survey examples for the repository's offline contract tests.
const fs = require("node:fs");
const { Parser } = require("commonmark");

const source = fs.readFileSync(process.argv[2], "utf8");
const walker = new Parser().parse(source).walker();
const examples = [];
for (let event = walker.next(); event; event = walker.next()) {
  const { node, entering } = event;
  if (!entering || node.type !== "code_block" || node.info !== "sh") continue;
  const command = node.literal.trim();
  const match = /^gh api graphql ([^']+)-f query='([^']+)'([\s\S]*)$/.exec(
    command,
  );
  if (match)
    examples.push({
      command,
      options: match[1],
      query: match[2],
      suffix: match[3],
    });
}

const projections = {};
for (const [name, query, filter] of [
  [
    "census",
    /\bnodes\s*\{\s*number\s+issueType\b/,
    /^\s*\|\s*jq -ce\s+'([^']+)'\s*$/,
  ],
  [
    "association",
    /closedByPullRequestsReferences\(includeClosedPrs/,
    /^\s*\\?\s*--jq\s+'([^']+)'\s*$/,
  ],
  [
    "dependency",
    /issueDependenciesSummary\s*\{\s*blockedBy/,
    /^\s*\\?\s*--jq\s+'([^']+)'\s*$/,
  ],
]) {
  const matching = examples.filter((example) => query.test(example.query));
  const example = matching.length === 1 && matching[0];
  const match = example && filter.exec(example.suffix);
  if (!match) throw Error("actual " + name + " projection unavailable");
  if (
    name === "census" &&
    !example.options.startsWith(
      "--paginate --slurp -f owner=<owner> -f name=<repo>",
    )
  ) {
    throw Error("the census must read the full paginated slurp");
  }
  projections[name] = {
    command: example.command,
    query: example.query,
    filter: match[1],
  };
}
process.stdout.write(JSON.stringify(projections) + "\n");
