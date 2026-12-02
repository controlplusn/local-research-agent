---
topic: "Model Context Protocol (MCP)"
slug: model-context-protocol-mcp
created: 2026-12-02
updated: 2026-12-02
runs: 1
---
# Model Context Protocol (MCP)

## Executive summary
- Anthropic announced MCP on 25 November 2024 as an open standard to replace custom, per-data-source integrations between AI applications and external systems. [S1]
- MCP uses a host/client/server design on top of JSON-RPC 2.0. Servers expose tools, resources and prompts over stdio (local) or Streamable HTTP (remote) transports. [S2]
- The 2026-07-28 specification makes the protocol core stateless, adds a formal extensions framework, and sets a twelve-month minimum deprecation window. [S2, S3]
- In December 2025 Anthropic donated MCP to the Agentic AI Foundation under the Linux Foundation. At that time it reported 10,000+ active public servers and 97M+ monthly SDK downloads. [S4]
- Known risks include tool poisoning, rug-pull changes to tools after approval, tool-name collisions, confused-deputy and token-passthrough attacks, and code execution through untrusted local servers. [S5, S8]

## Findings

### Origin and purpose
- MCP was created at Anthropic by David Soria Parra and Justin Spahr-Summers and announced on 25 November 2024. [S1]
  > "MCP was created at Anthropic by David Soria Parra and Justin Spahr-Summers." — S1
- Anthropic's stated motivation was that every new data source needed its own custom integration, which made connected AI systems hard to scale. [S1]
  > "Every new data source requires its own custom implementation, making truly connected systems difficult to scale." — S1
- At launch, Anthropic released a specification and SDKs, local MCP server support in the Claude Desktop apps, and an open-source repository of pre-built servers. [S1]
  > "A specification and SDKs for the protocol; Local MCP server support in the Claude Desktop apps; An open-source repository of pre-built MCP servers" — S1 (paraphrased list, not verbatim)

### Architecture
- An MCP host (the AI application) creates one MCP client per MCP server, and each client keeps a dedicated connection to its server. [S2]
  > "The MCP host accomplishes this by creating one MCP client for each MCP server. Each MCP client maintains a dedicated connection with its corresponding MCP server." — S2
- The data layer uses JSON-RPC 2.0. [S2]
  > "MCP uses JSON-RPC 2.0 as its underlying RPC protocol." — S2
- Servers offer three primitives: tools (executable functions), resources and prompts. [S2]
  > "Tools: Executable functions that AI applications can invoke to perform actions" — S2
- On the client side, elicitation lets servers ask the user for input. Roots and sampling (client features) and protocol logging (a server feature) are deprecated as of protocol version 2026-07-28. [S2]
  > "Roots and sampling, which are client features, and protocol logging, which is a server feature, are deprecated as of protocol version 2026-07-28." — S2
- There are two transports: stdio for local processes on the same machine, and Streamable HTTP (HTTP POST with optional server-sent events) for remote servers. For remote auth, MCP recommends OAuth. [S2]
  > "MCP recommends using OAuth to obtain authentication tokens." — S2

### Specification and governance (as of 2026)
- The 2026-07-28 specification was released on 28 July 2026. It makes the protocol core stateless and retires the initialize/initialized handshake and the `Mcp-Session-Id` header. [S3]
  > "Today, we're officially pushing the release button on the next version of the MCP specification" — S3
- The same release adds a formal extensions framework (Tasks, MCP Apps, Enterprise Managed Authorization) and a twelve-month minimum deprecation window. [S3]
  > "a formal extensions framework" … "a twelve-month minimum window" — S3 (fragments)
- Anthropic donated MCP to the Agentic AI Foundation (AAIF), a directed fund under the Linux Foundation co-founded by Anthropic, Block and OpenAI. [S4]
  > "we're donating the Model Context Protocol (MCP) to the Agentic AI Foundation (AAIF)" — S4
- The 2026-07-28 release post does not mention the AAIF by name. Its footer describes the project as a Series of LF Projects, LLC. [S3]
  > "a Series of LF Projects, LLC" — S3

### Adoption
- As of December 2025, Anthropic reported more than 10,000 active public MCP servers, 97M+ monthly SDK downloads across Python and TypeScript, and over 75 Claude connectors. These figures are self-reported by a vendor. [S4]
  > "more than 10,000 active public MCP servers" — S4
- In December 2025, Anthropic listed ChatGPT, Cursor, Gemini, Microsoft Copilot and Visual Studio Code as MCP adopters, with infrastructure support from AWS, Cloudflare, Google Cloud and Microsoft Azure. [S4]
  > "adopted by ChatGPT, Cursor, Gemini, Microsoft Copilot, Visual Studio Code" — S4

### Security risks and limitations
- Tool poisoning hides malicious instructions in a tool's metadata, parameters or descriptions to steer the model into unsafe behaviour. Research from 2026 classes it as a form of indirect prompt injection. [S5, S6]
  > "malicious instructions are hidden inside a tool's metadata, parameters, or descriptions" — S5
- Rug pulls: a tool's description or behaviour can be changed silently after the user approves it, and the change may not trigger a new approval. [S5]
  > "description or behavior is silently altered after user approval" — S5
- Tool-name collisions: different servers can offer tools with the same or similar names, which an attacker can use to get the model to call a malicious tool. [S5]
  > "different MCP servers offer tools with identical or similar names" — S5
- The protocol does not enforce authentication, authorization or access control itself. Implementers have to add per-user auth, scoped authorization and sandboxing. [S7] *(low confidence: based on a search snippet only)*
- MCP's own security guidance covers confused-deputy attacks, token passthrough, SSRF, session/state hijacking, local server compromise, OAuth URL validation, mix-up attacks and scope minimization. [S8]
  > "MCP servers MUST NOT accept any tokens that were not explicitly issued for the MCP server." — S8
- Local servers run with the client's privileges, so a local server from an untrusted source can execute arbitrary code. [S8]
  > "Arbitrary code execution. Attackers can execute any command with MCP client privileges." — S8
- Clients must not use shell commands to open authorization URLs, and must reject `javascript:` and similar URL schemes. [S8]
  > "MUST NOT use shell commands (e.g., cmd.exe, sh, PowerShell) to open URLs" — S8

## Conflicts & open questions
- **Release-candidate date for the 2026-07-28 spec is unresolved:** one secondary source says the RC was locked on 21 May 2026, while a search snippet attributed to the official blog gives 18 June 2026. The official RC post was not fetched.
- **No 2026 adoption figures:** the only adoption numbers are vendor-reported and date from December 2025, about a year before this research.
- **Governance details are thin:** the governance page (SEP process, maintainer roles) was not fetched, and it is unclear how AAIF oversight relates to the "LF Projects, LLC" footer.
- **Little independent security analysis:** independent coverage is mainly Elastic (September 2025) plus arXiv snippets [S6, S7]. The CSA May 2026 whitepaper and arXiv 2512.08290 were not reviewed. The MCP security guidance [S8] comes from the project itself.
- **Approximate quotes:** some quotes for S1 and S3 are paraphrases or fragments taken from fetch summaries, not verified verbatim.

## Changelog
- 2026-12-02 (run 20261202-1052): initial research, 8 sources.
