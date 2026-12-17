@~/.ai/AI_CONTEXT.md
@~/.ai/AI_CONTEXT_CLI.md

<!-- Claude Code のセッションはほぼ常に開発作業なので、AI_CONTEXT_CLI.md も無条件に import する -->

## Adding MCP Servers

`claude mcp add` で user scope の MCP サーバーを追加する場合は、`-s user` を付けて登録する。

~~~sh
claude mcp add -s user <name> -- <command>
claude mcp add -s user --transport http <name> <url>
~~~
