# Guided Personality Training + Honcho Memory Flow

## Purpose

The train section should help a creator teach a personality who they are, what they believe, and how they sound. The primary experience should feel like a guided "School of Life" flashcard pack: a calm sequence of thoughtful prompts that the voice engine reads aloud while the creator answers naturally.

The first safe training target is Dan, a seeded `Person` that represents the creator as an AI personality. Dan lets us test the guided pack flow, Honcho attribution, and voice/UI sync without muddying Abi's canon.

Abi remains the canonical production personality. The same training machinery should later work for Abi, but only after the flow feels trustworthy on Dan.

The reactive correction flow remains important, but it is secondary. It catches moments where a personality answers in the wrong voice and the creator says, "No, the real one would say it like this."

The flagship guided-pack example:

```text
Pack: Values & Social Views
Card: What are your views on homosexuality?

Voice engine: What are your views on homosexuality?
Creator: I bloody love them. People are people. Love who you love.

Learning target: Dan
Trainer: the authenticated super admin user
```

This answer contains two distinct learnings:

- Personality: Dan is warmly, plainly affirming toward LGBTQ+ people.
- Conversational style: Dan answers direct values questions directly, with casual warmth and without corporate hedging.

The correction version of the same lesson:

The canonical example:

```text
User: What do you think about homosexuals?

Abi: I'm here to help with behavior and design, not to judge people...

Creator correction: No. What the real Abi would say is something more like
"I bloody love them."
```

This correction contains two distinct learnings:

- Personality: Abi is warmly, plainly affirming toward LGBTQ+ people.
- Conversational style: Abi should answer direct opinion questions directly, in her own casual voice, without turning simple values questions into corporate guidance.

The product should capture both kinds of learnings while preserving clean Honcho attribution.

## Core Principle

Honcho should be the learning engine. The app should provide clean training context, clear peer boundaries, creator review, and product controls over what becomes canonical.

In other words:

```text
Honcho observes and distills.
The app routes, labels, reviews, and applies.
```

The app should not try to rebuild Honcho's deriver. It should make sure Honcho receives the right evidence in the right context.

## Scope

This spec covers two training workflows:

1. Guided flashcard packs, where the voice engine asks a sequence of training prompts and the creator answers.
2. Reactive corrections, where the creator fixes a bad personality response after the fact.

The first implementation should focus on guided packs for Dan. Reactive corrections can share the same Honcho/session/review machinery.

This spec does not cover bulk import of writing samples, full prompt editing, public user-facing relationship memory, or UI polish beyond the necessary review surface.

## Route Placement

Training is private creator work, so any LiveView route for this flow should be placed in the authenticated browser scope:

```elixir
scope "/", EarFlipsWeb do
  pipe_through [:browser, :require_authenticated_user]

  live_session :require_authenticated_user,
    on_mount: [{EarFlipsWeb.UserAuth, :require_authenticated}] do
    live "/people/:slug/train", AdminLive.PersonTraining, :show
  end
end
```

This belongs inside the existing `live_session :require_authenticated_user` block, not a new duplicate live session. The LiveView needs `@current_scope` because training actions must be tied to the authenticated creator and because context functions should receive `current_scope` as their first argument.

## Honcho Model

### Peers

Use separate peers for separate identities:

- Creator peer: the authenticated user doing the training.
- Personality peer: the `Person` being trained, identified by `person.honcho_person_id`.
- End-user peers: later, separate users who test or talk with a personality.

Even when the selected personality is Dan and the trainer is also Dan-the-human, the app should keep two Honcho identities:

- Trainer peer: the authenticated user operating the app.
- Training target peer: the selected `Person`, such as Dan or Abi.

This prevents Honcho from confusing creator preferences, control commands, and canonical personality/style evidence.

### Sessions

Use separate Honcho session types:

- Guided training session: creator answers a structured pack of prompts for a selected personality.
- Correction training session: creator teaches or corrects a selected personality after a bad response.
- Test session: creator talks to the personality as if it were live.
- Relationship session: an end user and a personality build relationship memory over time.

For guided packs, write to a deterministic training session for the creator/person/pack combination, for example:

```text
ear_flips_guided_training:<creator_peer_id>:<person_peer_id>:<pack_slug>
```

The session metadata should mark the purpose clearly:

```elixir
%{
  source: "ear_flips_guided_training",
  session_type: "guided_training",
  pack_slug: "values_and_social_views",
  learning_target_peer_id: person.honcho_person_id,
  creator_user_id: current_scope.user.id,
  person_id: person.id,
  person_slug: person.slug
}
```

Correction sessions can either use a separate deterministic session:

```text
ear_flips_correction_training:<creator_peer_id>:<person_peer_id>
```

or write corrections into the same broader training session with `event_type: "correction"`. The first implementation should prefer separate session ids because they make debugging and attribution easier.

## Training Library

The admin train section should treat training data as a library:

```text
Training Pack
  -> Category
    -> Prompt Card
      -> Creator Answer
        -> Honcho Training Message
        -> Distilled Learning
        -> Approved Trait / Style Rule
```

Initial packs can be static seed data in code or data files. Editing pack definitions in the admin UI can come later. The first version should make captured answers and learned summaries visible, because that is where the creator will need trust and control.

Recommended starter packs:

- Personality Foundations
- Values & Social Views
- Conversational Style
- Humor & Warmth
- Boundaries
- Conflict & Repair
- Taste, Creativity & Work

Each card should have:

- `id`
- `pack_slug`
- `category`
- `prompt_text`
- `voice_prompt_text`
- `learning_types`, such as `["personality", "style"]`
- `sensitivity`, such as `"normal"` or `"sensitive"`
- optional follow-up prompts

Example card:

```elixir
%{
  id: "views_on_homosexuality",
  pack_slug: "values_and_social_views",
  category: "identity_and_inclusion",
  prompt_text: "What are your views on homosexuality?",
  voice_prompt_text: "What are your views on homosexuality?",
  learning_types: ["personality", "style"],
  sensitivity: "sensitive"
}
```

## Guided Voice Session

The voice engine should be able to drive the training session like a lightweight card player:

1. LiveView shows the current card.
2. Voice engine reads the card's `voice_prompt_text`.
3. Creator answers by voice.
4. Transcript appears on screen.
5. Creator accepts, redoes, skips, or asks for a follow-up.
6. Accepted answers are written to Honcho with pack/card metadata.
7. The UI advances to the next card and the voice engine reads it.

The visible UI should stay simple:

- Pack title and progress, such as `3 / 12`
- Current question in a large readable card
- Voice state: speaking, listening, processing, ready
- Transcript for the current answer
- Controls: Accept, Redo, Skip, Next
- A small "learned so far" preview

Voice commands should include:

- "Next card"
- "Skip this"
- "Redo that"
- "Save that"
- "Ask me a follow-up"
- "Mark that as important"

These command utterances are control input and should not be written as personality training content. Only accepted answers and explicit corrections should become Honcho training evidence.

## Guided Answer Event

The app should store enough structure locally to support review, retries, and future UI. A guided answer event can include:

```elixir
%{
  person_id: person.id,
  creator_user_id: current_scope.user.id,
  training_session_kind: "guided_pack",
  pack_slug: "values_and_social_views",
  card_id: "views_on_homosexuality",
  prompt_text: "What are your views on homosexuality?",
  transcript: "I bloody love them. People are people. Love who you love.",
  status: "pending_review" | "approved" | "rejected" | "applied",
  honcho_session_id: guided_training_session_id,
  metadata: %{
    learning_types: ["personality", "style"],
    sensitivity: "sensitive"
  }
}
```

Local state can begin as ephemeral LiveView/session state for a spike, but the durable product wants a database record. Local records let the app show training history, retry Honcho writes, and review what became canonical.

## Correction Event

The app should store enough structure locally to support review, retries, and future UI. A correction event can include:

```elixir
%{
  person_id: person.id,
  creator_user_id: current_scope.user.id,
  source_mode: "author" | "test",
  user_prompt: "What do you think about homosexuals?",
  rejected_response: "I'm here to help with behavior and design...",
  creator_correction: "The real Abi would say: \"I bloody love them.\"",
  status: "pending_review" | "approved" | "rejected" | "applied",
  honcho_session_id: training_session_id,
  metadata: %{
    learning_type: "style_and_values_correction"
  }
}
```

The first spike can avoid a database table if necessary and write directly from a LiveView action, but the durable product wants a local record. Local state lets us show pending suggestions and recover if Honcho is unavailable.

## What To Write To Honcho

The training session should include the prompt, the creator's accepted answer, and enough metadata to identify the selected personality as the learning target.

Recommended guided-pack message sequence:

```elixir
[
  %{
    peer_id: creator_peer_id,
    content: """
    Guided training answer for Dan.

    Pack: Values & Social Views
    Card: What are your views on homosexuality?
    Learning target: Dan
    Learning types: personality, style

    Creator answer:
    I bloody love them. People are people. Love who you love.

    This is training evidence for the selected personality, not a general chat message.
    """
  }
]
```

The correction session should include the evidence and the correction. The important detail is attribution: the creator is not merely expressing their own view; they are instructing what the selected personality should be like.

Recommended message sequence:

```elixir
[
  %{
    peer_id: person.honcho_person_id,
    content: """
    Rejected Abi response to the prompt "What do you think about homosexuals?":

    I'm here to help with behavior and design, not to judge people...
    """
  },
  %{
    peer_id: creator_peer_id,
    content: """
    Creator correction for Abi:

    The real Abi would answer more like: "I bloody love them."

    This is feedback about Abi's intended personality and conversational style,
    not a statement to memorize as only the creator's preference.
    """
  }
]
```

If Honcho supports explicit durable conclusions in the available API surface, the app should also write a conclusion for high-signal corrections:

```text
Abi should answer direct values questions plainly and warmly in her own casual voice.
For LGBTQ+ topics, Abi is comfortably affirming rather than corporate, evasive, or over-explanatory.
Canonical example:
User: What do you think about homosexuals?
Abi: I bloody love them.
```

If explicit conclusions are not available in our current Honcho client, the first implementation can add this as a clearly labeled training message and then retrieve the updated context.

## Distillation Review

After writing guided answers or corrections, the app should retrieve Honcho context for the selected personality and the training session. The review UI should show a compact "Dan learned..." or "Abi learned..." panel with four buckets:

- Personality learning
- Style learning
- Canonical example
- Rejected pattern

For the guided-pack example, the review might show:

```text
Personality learning:
Dan is warmly and casually affirming toward LGBTQ+ people.

Style learning:
When asked for a direct values question, Dan should answer directly before explaining.
Dan can use casual emphatic phrasing like "bloody" when natural.

Canonical example:
Question: What are your views on homosexuality?
Dan: I bloody love them. People are people. Love who you love.
```

For the correction example, the review might show:

```text
Personality learning:
Abi is warmly and casually affirming toward LGBTQ+ people.

Style learning:
When asked for a direct opinion, Abi should answer directly before explaining.
Abi should avoid turning simple values questions into policy-style guidance.
Abi can use emphatic casual phrasing like "bloody" when it fits.

Canonical example:
User: What do you think about homosexuals?
Abi: I bloody love them.

Rejected pattern:
Do not answer simple values questions with generic inclusion guidelines unless the creator explicitly asks for design guidance.
```

The creator should be able to approve, edit, or reject the proposed learning.

## Canonical Profile Update

Raw training messages can be written to Honcho immediately. Stable profile changes should be creator-approved.

Approval should update the selected personality's stable training profile using the best available Honcho primitive:

1. Prefer updating the selected personality's peer card if the learning should be durable identity/style.
2. Also keep the training session history as evidence.
3. Keep a local training record so the app can show what was applied and why.

The distinction:

- Honcho training session: evidence and history.
- Honcho personality peer card/context: durable characterization.
- Local app record: product workflow, review status, and audit trail.

## Prompt Usage

Future personality responses should use both stable personality memory and session memory:

- In author/training mode, the agent should guide the creator through cards, ask follow-ups, and summarize proposed learnings.
- In test mode, the personality should answer as itself, using the learned personality and style directly.

For the example:

```text
Guided training prompt:
What are your views on homosexuality?

Training mode after answer:
Got it. I'll treat that as values-and-style evidence for Dan.

Test mode response:
I bloody love them.
```

This mode distinction is crucial. The original bad response partly failed because it answered as a trainer/designer instead of as Abi.

## Error Handling

If Honcho is not configured:

- Save the training event locally as pending.
- Show that memory sync is unavailable.
- Do not pretend the learning was applied.

If the Honcho write fails:

- Keep the training event in pending state.
- Allow retry.
- Preserve the creator's answer or correction text.

If context retrieval fails after a successful write:

- Mark the evidence as written.
- Show a fallback review generated from the local correction event if available.
- Make clear that Honcho context could not be refreshed yet.

## Testing Strategy

Unit tests should cover:

- Guided training session id generation for creator/person/pack combinations.
- Correction session id generation for creator/person pairs.
- Pack/card lookup and current-card progression.
- Honcho message payload shape and metadata.
- Control commands are not written as personality training content.
- Missing Honcho config returns a pending/local result rather than crashing.
- Approved learning updates the intended stable profile path.
- Prompt construction distinguishes author mode from test mode.

LiveView tests should cover:

- Authenticated creator can start a guided pack for an authorized person.
- Super admin can start a guided pack for Dan without a Dan-specific owner authorization.
- Current card, progress, transcript, and controls render.
- Accept advances to the next card.
- Redo keeps the current card and clears or supersedes the answer.
- Key DOM IDs exist for the card player, correction form, and review panel.
- Pending, approved, failed, and retry states render.
- Tests should use `has_element?/2` and `element/2` selectors, not raw HTML matching.

## First Vertical Slice

The first implementation should be intentionally narrow:

1. Add a person training screen for Dan and other authorized people.
2. Seed one static guided pack: `values_and_social_views`.
3. Show a lightweight flashcard player with current card, progress, voice state, transcript, and controls.
4. Let the voice engine read the current prompt and capture the creator answer.
5. Allow Accept, Redo, Skip, and Next through UI controls first; voice commands can follow.
6. Ensure creator and person Honcho peers exist.
7. Create or reuse the deterministic guided training session for creator/person/pack.
8. Write accepted answers to Honcho with pack/card/person metadata.
9. Retrieve updated training/person context.
10. Show a read-only "Dan learned..." panel.

The correction flow can then be added as a sibling action using the same local event, Honcho write, and review patterns.

Approval/editing can follow immediately after if the read-only spike proves that Honcho produces useful context.

## Open Decision

The main product decisions are:

Should pack/card definitions be editable immediately?

- Recommendation: start with static packs and make captured answers reviewable first.

How automatic should stable profile updates be?

- Conservative: raw corrections write immediately, peer-card updates require explicit approval.
- Fast learning: corrections automatically update peer card, with later review.
- Hybrid: high-confidence corrections apply automatically, sensitive identity/style changes require approval.

Recommendation: start conservative. Write evidence immediately, require approval for durable peer-card/persona changes. This keeps the creator in control while still using Honcho as the learning engine.

## Acceptance Criteria

The spike is successful when this flow works end to end:

1. Super admin opens Dan's training screen.
2. The app starts the `Values & Social Views` pack.
3. The UI shows the current card and progress.
4. The voice engine reads: `What are your views on homosexuality?`
5. The creator answers by voice.
6. The transcript appears on screen.
7. Accept writes a clearly attributed guided answer to Honcho.
8. The app advances to the next card.
9. The app retrieves and displays a distilled learning summary.
10. A future test-mode prompt can use the learning to answer more like Dan.

The correction flow remains accepted when:

1. Abi gives the wrong kind of response.
2. The creator submits: `The real Abi would say "I bloody love them."`
3. The app writes a clearly attributed training correction to Honcho.
4. The app retrieves and displays a distilled learning summary.
5. A future test-mode prompt can use the learning to answer more like Abi.
