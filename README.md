# Outbound Prospect Call List for Salesforce

A set of Lightning Web Components and Apex for outbound sales teams on Service Cloud Voice. Reps get a ranked list of prospects, an Agentforce-written call plan, a one-click call button, and the plan saved on the voice call record afterward.

Built as a demo for an outbound sales team. All prospect data in the box is made-up sample data.

## What is included

| Piece | What it does |
|---|---|
| `prospectCallList` (LWC) | Ranked prospect list for Home, App and Tab pages. Weighted priority score (0 to 100), high priority rows pinned and highlighted, every column sortable, CSAT, NPS, previous interactions, products owned and of interest, Agentforce meeting notes, Agentforce hover explanations on every metric, a Call button, and a Create Call Plan button. |
| `outboundCallButton` (LWC) | A Launchpad-styled call button for Case, Account, Contact, Opportunity, Home and App pages. Dials the current record, a lookup field on it, a hardcoded Account or Contact Id, or a hardcoded phone number. Uses `lightning-click-to-dial`, so it hands the call to the registered softphone (Service Cloud Voice, Partner Telephony or Open CTI). |
| `voiceCallPlan` (LWC) | Shows the saved call plan as a card on the VoiceCall record page, with a badge for whether it was created before the call. |
| `ProspectIndustryData` (Apex) | Ten industry scenarios of six made-up prospects each: Retail Banking, Commercial Banking, Asset Management, Wealth Management, Financial Advisors, Insurance Brokerages, Insurance Agents, Insurance Carriers, Wealth Advisors and Tax Advisors. |
| `ProspectCallListController` (Apex) | Sample data, weighted scoring, Agentforce notes and plan generation (with a rules-based fallback), and saving the plan to the voice call. |
| `OutboundCallTargetController` (Apex) | Resolves which number the call button dials. `with sharing`, user mode SOQL, describe-validated field names. |
| `Prospect_Call_Assistant` (prompt template) | Flex prompt template that writes the meeting notes and the call plan. |
| `Outbound_Call_Button` (permission set) | Apex class access, plus read and edit on VoiceCall and the two new fields. |
| `VoiceCall.Call_Plan__c` | Long text area (32,000) holding the call plan. |
| `VoiceCall.Call_Plan_Created_Before_Call__c` | Checkbox: the plan existed before the call was placed. |
| `Prospect_Call_Home` (Flexipage) | A Home page with the Prospect Call List on it. Deployed inactive. |
| `VoiceCallFollowUpTask` (Apex) + `VoiceCallFollowUpTaskTrigger` | Creates one open follow-up Task when any inbound, outbound, callback or transfer call ends, assigned to the call owner. See *Automatic follow-up task*. |

## How it works

1. The rep picks a prospect and clicks **Create Call Plan**. The list calls the prompt template through `ConnectApi.EinsteinLLM.generateMessagesForPromptTemplate` and shows talking points, a do-not-discuss list, an opener and a next step. If the template is missing, inactive or fails, a rules-based plan is shown and labeled as such.
2. If the rep clicks **Call** with no plan, a dialog stops them and offers Create Call Plan. Choosing **Call anyway** shows a second, more detailed prompt before the call is placed.
3. When the call is placed, the list looks for the VoiceCall record (it only exists once the softphone connects), retrying every 5 seconds for up to 2 minutes. It matches an Outbound voice call from the last 30 minutes, owned by or created by the rep, whose `ToPhoneNumber` has the same last 10 digits as the prospect.
4. It writes the plan to `Call_Plan__c` and ticks `Call_Plan_Created_Before_Call__c` only if the plan existed before the call was placed. A plan created after the call started is still saved, with the box unchecked.

### Automatic follow-up task

When a voice call ends (inbound, outbound, callback or transfer), a trigger creates one open Task:

- **When:** the first save where `CallDisposition`, `CallDurationInSeconds` or `CallEndDateTime` is set. Disposition and duration are written by the telephony system and can't be set from Apex, so the end time also counts. Internal, coach and bridge legs are skipped.
- **Assigned to:** the first active user among the VoiceCall owner, `VoiceCall.UserId`, the Omni-Channel agent who accepted the call, and the owner of the related record. Inbound calls can stay owned by a queue, and a Task cannot be owned by a queue, so the fallbacks matter. No user found means no Task.
- **Linked to:** a Contact or Lead goes on Name (WhoId); the related record (Case, Account, Opportunity and so on) goes on Related To (WhatId).
- **Content:** subject such as "Follow up: outbound call with +1 415 555 0101 (no-answer)", due the next business day, with the outcome, duration, the call plan from before the call and a link to the voice call.
- **No duplicates:** the VoiceCall Id is stored in the standard Task `CallObject` field and checked before insert, so later updates to the call by other automation do not create a second Task.

To turn it off, deactivate `VoiceCallFollowUpTaskTrigger`. Change the call types or due date in the constants at the top of `VoiceCallFollowUpTask`.

### Priority score

CSAT 20, NPS 20, buying interest 25, engagement 20, recency 15. High is 70 or more, Medium is 50 to 69, Low is below 50.

## Requirements

- A Salesforce org with Service Cloud Voice, Partner Telephony or an Open CTI softphone, so `lightning-click-to-dial` has something to dial with, and so VoiceCall records exist.
- Einstein generative AI and Prompt Builder enabled, for the prompt template. Without it the list still works and falls back to rules-based plans.
- Salesforce CLI (`sf`) and API version 68.0.

## Set up

1. Deploy everything:

   ```bash
   sf project deploy start --source-dir force-app --target-org <your-org-alias>
   ```

2. Assign the permission set to each rep:

   ```bash
   sf org assign permset --name Outbound_Call_Button --target-org <your-org-alias>
   ```

3. Activate the prompt template. The template deploys without a version identifier because the org assigns its own. After the first deploy, retrieve it, copy the `versionIdentifier` of the published version into `<activeVersionIdentifier>` in `Prospect_Call_Assistant.genAiPromptTemplate-meta.xml`, and deploy again. Published versions are immutable, so change the wording by adding a new version. Until this is done the list shows rules-based plans.

4. Show the new fields. Add `Call Plan` and `Call Plan Created Before Call` to your VoiceCall page layout.

5. Add the `Voice Call Plan` component to your VoiceCall Lightning record page in App Builder (the Details tab works well).

6. Add the `Prospect Call List` component to a Home or App page, or activate the included `Prospect Call Home` page. Add `Outbound Call Button` wherever you want a standalone call button.

7. Optional: run the tests.

   ```bash
   sf apex run test --class-names OutboundCallTargetControllerTest --synchronous --target-org <your-org-alias>
   sf apex run test --class-names ProspectCallListControllerTest --synchronous --target-org <your-org-alias>
   ```

## Configure in Lightning App Builder

**Prospect Call List** (Home and App pages)

- **Industry scenario**: a drop down (Default plus the ten industries above) that swaps the sample prospects, interactions and talking points. Saved with the page. Ignored when custom prospect data is filled in.
- Title, subtitle (or hide it), logo URL and alt text.
- Primary, accent and high priority colors, and the column header gradient (or plain headers).
- **Product fit potential** column: a product the prospect does not have yet that could be relevant. Change it per prospect with `name=Product` pairs, for example `Lauren Bailey=Roth IRA, Larry Baxter=HELOC` (name can be the contact, company or prospect id). Each suggestion carries an Agentforce likelihood percentage: the historical attach rate of the product in the industry plus customer factors (CSAT, NPS, recency, products held, stated interest). It is an illustrative scoring model with made-up rates, not a trained model. Hide the column with the column toggle.
- Hide any column, and rename columns with `id=Name` pairs, for example `score=Priority, csat=Satisfaction`. Column ids: `score, prospect, lastContact, csat, nps, interactions, owned, interest, fit, notes, call`.
- Replace the sample data with your own JSON array. Each object takes `id, company, contactName, title, phone, employees, csat (0 to 5), nps (0 to 10), daysSinceContact, productsOwned [], productsInterested [], productFit, sensitiveTopics [], interactions [{when_x, channel, summary}], meetingNotes`. Scores are calculated for you.

**Outbound Call Button**

- Mode: This record, Lookup field, Specific record, or Specific phone number.
- Lookup field, target record Id, phone number, target name, phone field, button label, style, and whether to show the target under the button.

Colors on the list flow into the call buttons inside it.

## Events

`outboundCallButton` raises a cancelable `beforecall` event before dialing and a `callplaced` event after. It has a public `callAnyway()` method that skips the check. The Prospect Call List uses these for the no-plan warning and for saving the plan. Other pages are unaffected unless something listens.

## Known limits

- Not tested with every telephony vendor. The plan is saved by matching an Outbound VoiceCall on `ToPhoneNumber`, so vendors that fill those fields differently will need the match adjusted in `saveCallPlanToVoiceCall`. The **Save to voice call** button in the plan card retries on demand.
- Only calls placed from the Prospect Call List save a plan. The standalone call button has no plan to save.
- Hover explanations are rules-written, not generated per hover, to keep them instant.
- Sample prospects are illustrative. Do not load real customer data into the sample JSON of a shared demo org.
- The Case paths of the call target resolver are covered by tests only in orgs where Case inserts are not blocked by existing flows.

## Notes on the design

The look follows a Launchpad style: gradient border cards, a gradient icon tile, a cyan to purple rule, uppercase purple labels, and pill buttons (filled gradient, or white with a cyan edge and purple text).
