# heydude — Multi-Agent Feature Development System

**heydude** is a multi-agent swarm that builds software features end-to-end, from discovery to deployment, right inside your terminal.

```
heydude I want to build a CLI expense tracker
```

The system runs 3 phases within a single opencode session:

1. **Product Discovery** — Refines your idea into concrete requirements
2. **Architecture** — Decides tech stack and approach (DDD? Cloud? Simple CRUD?)
3. **Implementation** — Builds features incrementally (vertical slices), TDD-first

## How It Works

```
You describe what you want to build
  → Product Discovery Agent iterates with you until requirements are solid
  → Architect Agent recommends tech stack tailored to your needs
  → Implementation Agents build features one by one, priority order
    Spec (TDD) → Domain (if DDD) → Application → Web API → Infrastructure → Cloud (if needed)
  → SecOps Unc reviews for vulnerabilities
  → The Chief does final quality check
  → You get working, tested, reviewed code
```

Each agent is a specialized opencode subagent with domain-specific prompts and tool permissions.

## Installation

### Prerequisites

- [opencode](https://opencode.ai) installed on your machine
- An API key configured for at least one LLM provider (e.g., Anthropic, OpenAI)

### Install

```bash
# Clone the repo
git clone https://github.com/lstbob/heydude.git ~/heydude

# Add to your PATH (add this to ~/.bashrc or ~/.zshrc)
export PATH="$HOME/heydude:$PATH"
```

### Verify

```bash
heydude --help
# Output: Usage: heydude <what do you want to build?>
```

## Usage

Navigate to any project directory and run:

```bash
cd ~/projects/my-app
heydude I want to build a REST API for managing team tasks with PostgreSQL
```

The system will:

### Phase 1: Product Discovery

The coordinator asks structured questions to refine your idea:

- What problem are you solving?
- Who is this for?
- What does success look like?
- Scale, timeline, budget constraints?

You answer naturally in conversation. The loop continues until you're satisfied.

```
Coordinator: "On a scale of 1-5, how confident is this?"
You: "5, let's proceed"
```

After you approve, **SecOps Unc** and **The Chief** review the requirements for security concerns and feasibility. Any findings are resolved before moving on.

Say `proceed to architecture` when ready.

### Phase 2: Architecture

The architect agent analyzes your requirements and recommends:

- Language & framework (Python/FastAPI, TypeScript/NestJS, Go, etc.)
- Architecture pattern (layered, DDD, hexagonal, etc.)
- Database (PostgreSQL, SQLite, etc.)
- Hosting (VM, Docker, K8s, serverless)
- CI/CD approach

You review, discuss, and approve.

After you approve, **SecOps Unc** reviews the architecture for attack surface, authentication, data protection, and secrets management. **The Chief** reviews for engineering soundness — are the abstractions right? Will it scale operationally? Findings are resolved before Phase 3 begins.

### Phase 3: Feature Implementation

Features are built one by one in priority order. Each feature is a vertical slice:

```
Feature #1 (highest priority)
  → Spec agent writes tests (TDD Red phase)
  → Domain agent implements business logic (if DDD needed)
  → Application agent implements use cases
  → Web API agent implements endpoints (matching OpenAPI spec)
  → Infrastructure agent wires DB, CI/CD, logging
  → All tests pass ✓
  → SecOps Unc reviews for vulnerabilities ✓
  → The Chief does final quality check ✓

Feature #2 → Feature #3 → ...
```

You're notified whenever a decision outside the agreed spec is needed.

## Architecture

```
┌──────────────────────────────────────────────────────────────┐
│                     heydude CLI                                │
│  Sets OPENCODE_CONFIG + OPENCODE_CONFIG_DIR, launches         │
│  opencode --agent swarm-coordinator --prompt "..."            │
└────────────────────────────┬─────────────────────────────────┘
                             │
┌────────────────────────────▼─────────────────────────────────┐
│                   Coordinator (Phase 1-3)                      │
│  Loads discovery skill, tasks architect & impl agents         │
└──┬──────┬──────┬──────┬──────┬──────┬──────┬──────┬──────────┘
   │      │      │      │      │      │      │      │
   ▼      ▼      ▼      ▼      ▼      ▼      ▼      ▼
┌──────┐┌──────┐┌──────┐┌──────┐┌──────┐┌──────┐┌──────┐┌──────┐
│Discov││Arch  ││Spec  ││Domain││App   ││Web   ││SecOps││Chief │
│(Skill)││(Sub) ││(Sub) ││(Sub)*││(Sub) ││API   ││(Sub) ││(Sub) │
│      ││      ││(TDD) ││      ││      ││(Sub) ││Review││Review│
└──────┘└──────┘└──────┘└──────┘└──────┘└──────┘└──────┘└──────┘
   ───┬───   ───┬───        │      ││     │
      │         │           │      ││     │
  Phase 1    Phase 2        ▼      ▼▼     ▼
                          ┌──────┐┌──────┐
                          │Infra ││Cloud │
                          │(Sub) ││(Sub)*│
                          └──────┘└──────┘
                          * Conditional — activated if architect decides
```

### Agents

| Agent | Role | Activated |
|-------|------|-----------|
| **Coordinator** | Orchestrates everything, interacts with you | Always |
| **Architect** | Tech stack, architecture, ADRs | Phase 2 |
| **Spec/TDD** | Writes tests before code | Phase 3 |
| **Domain** | DDD entities, VOs, domain services | Only if DDD chosen |
| **Application** | Use cases, DTOs, mappers | Always |
| **Web API** | REST/gRPC endpoints, OpenAPI compliance | Always |
| **Infrastructure** | DB, repos, CI/CD, logging, telemetry | Always |
| **Cloud** | Docker, K8s, Terraform, monitoring | Only if cloud needed |
| **SecOps Unc** | Security review, threat modeling, vuln scanning | Phase 1-3 (always) |
| **The Chief** | Final code review, bug finding, quality gate | Phase 1-3 (always) |

## Repo Structure

```
heydude/
├── heydude                      # CLI entry point (add this to $PATH)
├── opencode.json                # Global config (skill permissions)
├── AGENTS.md                    # Swarm protocol rules
├── README.md
├── samples/                     # Example projects built with heydude
│
├── .opencode/
│   ├── agents/                  # System prompts for each agent
│   │   ├── swarm-coordinator.md
│   │   ├── swarm-architect.md
│   │   ├── swarm-spec.md
│   │   ├── swarm-domain.md
│   │   ├── swarm-application.md
│   │   ├── swarm-web-api.md
│   │   ├── swarm-infrastructure.md
│   │   ├── swarm-cloud.md
│   │   ├── swarm-secops.md
│   │   └── swarm-chief.md
│   ├── skills/
│   │   └── swarm-discovery/     # Product discovery skill
│   └── swarm/
│       ├── artifacts/           # Shared outputs (requirements, ADRs, specs)
│       └── state/               # Per-agent working memory
```

The `heydude` script lives at the repo root, not inside `.opencode/`, because:

- It needs to be on your `$PATH` to run from any directory
- It's a thin wrapper that sets `OPENCODE_CONFIG` + `OPENCODE_CONFIG_DIR` pointing to the repo, then launches `opencode --agent swarm-coordinator --prompt "..."`

All agent prompts and permissions auto-register from `.opencode/agents/*.md` — no additional config needed when adding new agents.

## How Code Generation Works

Generated source code is written to **your current working directory**, not the heydude repo. The `heydude` script uses `OPENCODE_CONFIG_DIR` to keep all agent config in the repo while code lands in your project.

The standard layout created by the architect agent looks like:

```
src/
├── domain/          # Domain logic (if DDD)
├── application/     # Use cases
├── web-api/         # Controllers
└── infrastructure/  # DB, repos, CI/CD
tests/
├── unit/
└── integration/
deploy/              # Docker, K8s, Terraform (if cloud)
```

## Requirements

- [opencode](https://opencode.ai) v0.1.x or newer
- macOS, Linux, or WSL2

## License

MIT
