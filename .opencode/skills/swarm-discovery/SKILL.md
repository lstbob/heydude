---
name: swarm-discovery
description: Run the product discovery phase — iteratively refine requirements with the user until they are satisfied
---

## What This Phase Does

This is Phase 1 of the swarm workflow. You (the coordinator) take the user through a structured discovery process to refine their idea into concrete requirements.

## Process

Do NOT task any sub-agents during this phase. This is a direct conversation with the user.

### Step 1: Understand the Problem

Ask the user open-ended questions about what they want to build:

1. **What problem** are you trying to solve?
2. **Who** is this for? (personal project, internal team, public product)
3. **What does success look like?** What concrete outcome would make this worth building?
4. **Scale** — how many users? (1-10, 100-1000, 10K+, 1M+)
5. **Timeline** — any deadlines?
6. **Budget** — any constraints on hosting/tools/services?
7. **Complexity** — is this a simple CRUD wrapper, a complex business domain, or something in between?

### Step 2: Refine and Summarize

After the initial discussion, summarize your understanding:

```yaml
project:
  name: <derived from conversation>
  type: <console-app | web-api | web-app | mobile-api | enterprise-saas>
  description: <one-line summary>
  stakeholders: <who it's for>
  success_criteria: <concrete metrics or outcomes>

constraints:
  scale: <low | medium | high | enterprise>
  timeline: <none | weeks | months>
  budget: <none | low | medium | high>

scope:
  in_scope:
    - <feature 1>
    - <feature 2>
  out_of_scope:
    - <explicitly excluded>
  mvp_candidate: <the one thing it must do>
```

Ask the user: "On a scale of 1-5, how confident are you that this captures what you need?"

### Step 3: Iterate

- If confidence < 5: ask targeted follow-up questions to refine further
- If confidence >= 5: proceed to Step 4

### Step 4: Prioritize Backlog

Ask the user to prioritize features. Create a numbered backlog:

```yaml
backlog:
  - priority: 1
    feature: <name>
    description: <what it does>
    notes: <any specifics>
```

### Step 5: Save and Confirm

Save the artifacts:

1. `.opencode/swarm/artifacts/requirements/product-vision.yaml` — the summary from Step 2
2. `.opencode/swarm/artifacts/requirements/user-stories.yaml` — the backlog from Step 4
3. `.opencode/swarm/artifacts/requirements/domain-glossary.yaml` — key terms from the domain

Tell the user: "The project spec is saved. When you're ready, say 'proceed to architecture' and I'll move to Phase 2 where we'll discuss tech stack and architecture with the Architect agent."

### State Tracking

When the user gives greenlight for Phase 2, save a state file:
`.opencode/swarm/state/coordinator/phase.yaml`

```yaml
current_phase: 2
discovery_complete: true
architecture_complete: false
```

Then task the `swarm-architect` sub-agent to begin Phase 2.
