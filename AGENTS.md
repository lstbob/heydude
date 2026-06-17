# Swarm — Multi-Agent Feature Development System

## Overview

This project uses a multi-agent swarm to build software features end-to-end.
The system runs in 3 phases within a single opencode session.

## Phases

### Phase 1: Product Discovery
- **Agent**: Coordinator (loads `swarm-discovery` skill)
- **Goal**: Refine requirements with the user until they are satisfied
- **Output**: `.opencode/swarm/artifacts/requirements/`
- **Exit**: User says "go" or "proceed"

### Phase 2: Architecture
- **Agent**: Coordinator + `swarm-architect` sub-agent
- **Goal**: Decide tech stack, architecture pattern, and which agents are needed
- **Output**: `.opencode/swarm/artifacts/architecture/` (ADRs)
- **Exit**: User approves tech stack

### Phase 3: Feature Implementation
- **Agent**: Coordinator + implementation sub-agents
- **Goal**: Build features one by one in priority order (vertical slices)
- **Process**: Spec → Domain* → Application → Web API → Infrastructure → Cloud*
  (* only if selected by architect)
- **Output**: Working, tested source code in `src/`
- **Exit**: All features implemented and tested

## Agents

| Agent | Mode | Active In | Responsibility |
|-------|------|-----------|----------------|
| `swarm-coordinator` | primary | Phases 1-3 | Orchestration, user interaction, validation |
| `swarm-architect` | subagent | Phase 2 | Tech stack, architecture, ADRs |
| `swarm-spec` | subagent | Phase 3 | Tests (Red phase), OpenAPI specs |
| `swarm-domain` | subagent | Phase 3* | DDD entities, VOs, domain services |
| `swarm-application` | subagent | Phase 3 | Use cases, DTOs, application services |
| `swarm-web-api` | subagent | Phase 3 | Controllers, middleware, OpenAPI compliance |
| `swarm-infrastructure` | subagent | Phase 3 | DB, repos, CI/CD, logging, telemetry |
| `swarm-cloud` | subagent | Phase 3* | Docker, K8s, Terraform, monitoring |
| `swarm-secops` | subagent | Phases 1-3 | Security review, threat modeling, vulnerability scanning |
| `swarm-chief` | subagent | Phases 1-3 | Final code review, bug finding, quality gate |

*Conditional — activated only if the architect determines they're needed.

## Protocol

1. The **coordinator** is the primary agent you interact with throughout
2. Sub-agents are invoked via the `task` tool for specific, scoped work
3. Each sub-agent invocation is stateless — all context is passed via the task description and shared files
4. Shared artifacts live in `.opencode/swarm/artifacts/`
5. Agent state files live in `.opencode/swarm/state/`
6. When a sub-agent encounters a decision outside the agreed spec, it flags it in its response
7. The coordinator presents out-of-scope decisions to the user before proceeding

## Directory Layout

```
.opencode/
  agents/             # System prompt files for each agent
  skills/
    swarm-discovery/  # Product discovery skill
  swarm/
    artifacts/
      requirements/   # Phase 1 output
      architecture/   # Phase 2 output (ADRs)
      specs/          # Per-feature OpenAPI specs
    state/            # Per-agent working memory
```

## Starting a Session

Start a session with the coordinator agent:

```
opencode
```

Then describe what you want to build. The coordinator will load the discovery skill and begin Phase 1.
