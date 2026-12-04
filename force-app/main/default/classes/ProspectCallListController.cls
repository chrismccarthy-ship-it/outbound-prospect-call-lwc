/**
 * Data and call-plan logic for the Prospect Call List component.
 *
 * The prospect rows are ILLUSTRATIVE seed data shaped for an ADP-style sales dialer demo. Swap getProspects()
 * for SOQL over real Account / Contact / Case / Task / Asset data when the component goes beyond a demo.
 * Meeting notes and the call plan are rule-based today; the seam to call an Agentforce prompt template is
 * buildPlan() and the notes field.
 *
 * Weighted score, 0 to 100:
 *   CSAT 20, NPS 20, Buying interest 25, Engagement 20, Recency 15.
 */
public with sharing class ProspectCallListController {

    public static final Integer HIGH_THRESHOLD = 70;
    public static final Integer MEDIUM_THRESHOLD = 50;

    public class Interaction {
        @AuraEnabled public String when_x;
        @AuraEnabled public String channel;
        @AuraEnabled public String summary;
        public Interaction() {}
        public Interaction(String w, String c, String s) { when_x = w; channel = c; summary = s; }
    }

    public class Prospect {
        @AuraEnabled public String id;
        @AuraEnabled public String industry;
        @AuraEnabled public String company;
        @AuraEnabled public String contactName;
        @AuraEnabled public String title;
        @AuraEnabled public String phone;
        @AuraEnabled public Integer employees;
        @AuraEnabled public Decimal csat;            // 1 to 5
        @AuraEnabled public Integer nps;             // 0 to 10 survey answer
        @AuraEnabled public Integer daysSinceContact;
        @AuraEnabled public List<String> productsOwned = new List<String>();
        @AuraEnabled public List<String> productsInterested = new List<String>();
        @AuraEnabled public String productFit;      // a product they do not own that could be relevant
        @AuraEnabled public Map<String, Integer> fitScores = new Map<String, Integer>();  // product to likelihood %, 5 to 95
        @AuraEnabled public Map<String, Integer> fitBase = new Map<String, Integer>();    // product to historical attach rate %
        @AuraEnabled public List<String> fitFactors = new List<String>();                 // customer factors, signed points
        @AuraEnabled public List<String> sensitiveTopics = new List<String>();
        @AuraEnabled public List<Interaction> interactions = new List<Interaction>();
        @AuraEnabled public String meetingNotes;
        @AuraEnabled public Integer score;
        @AuraEnabled public String priority;         // High, Medium, Low
        @AuraEnabled public Integer csatPoints;
        @AuraEnabled public Integer npsPoints;
        @AuraEnabled public Integer interestPoints;
        @AuraEnabled public Integer engagementPoints;
        @AuraEnabled public Integer recencyPoints;
    }

    public class CallPlan {
        @AuraEnabled public String headline;
        @AuraEnabled public List<String> talkAbout = new List<String>();
        @AuraEnabled public List<String> avoid = new List<String>();
        @AuraEnabled public String opener;
        @AuraEnabled public String nextStep;
        @AuraEnabled public String source;       // Agentforce or Rules
    }

    /**
     * customJson, when supplied, replaces the built-in sample prospects. It is a JSON array of objects with the
     * Prospect fields: id, company, contactName, title, phone, employees, csat, nps, daysSinceContact,
     * productsOwned, productsInterested, sensitiveTopics, interactions [{when_x, channel, summary}], meetingNotes.
     * Scores are always calculated here, so supplied scores are ignored.
     * industry picks a built-in scenario from ProspectIndustryData when customJson is blank; blank or Default is the original sample.
     */
    @AuraEnabled
    public static List<Prospect> getProspects(String customJson, String industry) {
        List<Prospect> rows;
        String rateKey;
        if (!String.isBlank(customJson)) {
            rows = parseCustom(customJson);
            rateKey = null;
        } else if (ProspectIndustryData.isIndustry(industry)) {
            rows = ProspectIndustryData.rows(industry);
            rateKey = industry;
        } else {
            rows = seed();
            rateKey = ProspectIndustryData.DEFAULT_LABEL;
        }
        for (Prospect p : rows) {
            score(p);
            fit(p, rateKey);
        }
        return rows;
    }

    private static List<Prospect> parseCustom(String customJson) {
        List<Prospect> rows;
        try {
            rows = (List<Prospect>) JSON.deserialize(customJson, List<Prospect>.class);
        } catch (Exception e) {
            throw new AuraHandledException('The custom prospect data is not valid JSON for this list: ' + e.getMessage());
        }
        Integer n = 0;
        for (Prospect p : rows) {
            n++;
            p.id = String.isBlank(p.id) ? 'C-' + String.valueOf(n).leftPad(3, '0') : p.id;
            p.company = String.isBlank(p.company) ? 'Prospect ' + n : p.company;
            p.contactName = String.isBlank(p.contactName) ? 'Contact' : p.contactName;
            p.title = p.title == null ? '' : p.title;
            p.employees = p.employees == null ? 0 : p.employees;
            p.csat = p.csat == null ? 0 : (p.csat > 5 ? 5 : (p.csat < 0 ? 0 : p.csat));
            p.nps = p.nps == null ? 0 : (p.nps > 10 ? 10 : (p.nps < 0 ? 0 : p.nps));
            p.daysSinceContact = p.daysSinceContact == null ? 60 : p.daysSinceContact;
            p.productsOwned = p.productsOwned == null ? new List<String>() : p.productsOwned;
            p.productsInterested = p.productsInterested == null ? new List<String>() : p.productsInterested;
            p.sensitiveTopics = p.sensitiveTopics == null ? new List<String>() : p.sensitiveTopics;
            p.interactions = p.interactions == null ? new List<Interaction>() : p.interactions;
            p.meetingNotes = p.meetingNotes == null ? '' : p.meetingNotes;
        }
        return rows;
    }

    public static final String TEMPLATE = 'Prospect_Call_Assistant';

    @AuraEnabled
    public static CallPlan createCallPlan(String prospectId, String customJson, String industry) {
        Prospect p = find(prospectId, customJson, industry);
        CallPlan plan = null;
        String raw = runTemplate(facts(p), 'PLAN');
        if (raw != null) {
            plan = parsePlan(raw);
        }
        if (plan == null) {
            plan = buildPlan(p);
            plan.source = 'Rules';
        }
        return plan;
    }

    /** Meeting notes written by the prompt template, falling back to the stored notes. */
    @AuraEnabled
    public static String generateNotes(String prospectId, String customJson, String industry) {
        Prospect p = find(prospectId, customJson, industry);
        String raw = runTemplate(facts(p), 'NOTES');
        return String.isBlank(raw) ? p.meetingNotes : raw.trim();
    }

    public class SaveResult {
        @AuraEnabled public Boolean saved = false;
        @AuraEnabled public Id voiceCallId;
        @AuraEnabled public String voiceCallName;
        @AuraEnabled public String message;
    }

    public static final Integer VOICE_CALL_WINDOW_MINUTES = 30;

    /**
     * Writes the call plan to the Call Plan field of the voice call this user placed to that number in the
     * last 30 minutes, and ticks Call Plan Created Before Call when the plan existed before the call was placed. The voice call record only exists once the softphone connects, so the caller retries.
     * Returns a message instead of throwing so the page can show it inline.
     */
    @AuraEnabled
    public static SaveResult saveCallPlanToVoiceCall(String phone, String planText, Boolean planCreatedBeforeCall) {
        SaveResult result = new SaveResult();
        String wanted = lastTenDigits(phone);
        if (String.isBlank(wanted) || String.isBlank(planText)) {
            result.message = 'A phone number and a call plan are both needed.';
            return result;
        }
        try {
            Id me = UserInfo.getUserId();
            Datetime since = Datetime.now().addMinutes(-VOICE_CALL_WINDOW_MINUTES);
            List<VoiceCall> calls = [
                SELECT Id, Name, ToPhoneNumber
                FROM VoiceCall
                WHERE CreatedDate >= :since AND CallType = 'Outbound' AND (OwnerId = :me OR UserId = :me OR CreatedById = :me)
                WITH USER_MODE
                ORDER BY CreatedDate DESC
                LIMIT 50
            ];
            for (VoiceCall vc : calls) {
                if (lastTenDigits(vc.ToPhoneNumber) == wanted) {
                    // Update a clean record: the queried one carries read-only fields that user mode would reject.
                    VoiceCall change = new VoiceCall(
                        Id = vc.Id,
                        Call_Plan_Created_Before_Call__c = planCreatedBeforeCall == true,
                        Call_Plan__c = planText.length() > 32000 ? planText.left(32000) : planText
                    );
                    update as user change;
                    result.saved = true;
                    result.voiceCallId = vc.Id;
                    result.voiceCallName = vc.Name;
                    return result;
                }
            }
            result.message = 'No outbound voice call to that number was found in the last '
                + VOICE_CALL_WINDOW_MINUTES + ' minutes.';
        } catch (Exception e) {
            result.message = 'Could not save the plan to the voice call: ' + e.getMessage();
        }
        return result;
    }

    @TestVisible
    private static String lastTenDigits(String phone) {
        if (String.isBlank(phone)) {
            return null;
        }
        String digits = phone.replaceAll('[^0-9]', '');
        return digits.length() > 10 ? digits.right(10) : digits;
    }

    private static Prospect find(String prospectId, String customJson, String industry) {
        for (Prospect p : getProspects(customJson, industry)) {
            if (p.id == prospectId) {
                return p;
            }
        }
        throw new AuraHandledException('Prospect not found.');
    }

    @TestVisible
    private static String facts(Prospect p) {
        List<String> lines = new List<String>{
            'Company: ' + p.company,
            'Industry: ' + (String.isBlank(p.industry) ? 'not specified' : p.industry),
            'Contact: ' + p.contactName + ', ' + p.title,
            (p.employees != null && p.employees > 0 ? 'Employees: ' + p.employees : 'Prospect type: individual or household'),
            'Priority: ' + p.priority + ' (score ' + p.score + ' of 100)',
            'CSAT: ' + p.csat + ' of 5',
            'NPS answer: ' + p.nps + ' of 10',
            'Days since last contact: ' + p.daysSinceContact,
            'Products owned: ' + (p.productsOwned.isEmpty() ? 'none' : String.join(p.productsOwned, ', ')),
            'Products of interest: ' + (p.productsInterested.isEmpty() ? 'none' : String.join(p.productsInterested, ', ')),
            'Sensitive topics: ' + (p.sensitiveTopics.isEmpty() ? 'none' : String.join(p.sensitiveTopics, ' | ')),
            'Interactions, newest first:'
        };
        for (Interaction i : p.interactions) {
            lines.add('- ' + i.when_x + ', ' + i.channel + ': ' + i.summary);
        }
        lines.add('Stored meeting notes: ' + p.meetingNotes);
        return String.join(lines, '\n');
    }

    /** Returns the model text, or null when the template is missing, inactive or the call fails (always the case in tests). */
    private static String runTemplate(String facts, String task) {
        if (Test.isRunningTest()) {
            return null;
        }
        try {
            ConnectApi.EinsteinPromptTemplateGenerationsInput input = new ConnectApi.EinsteinPromptTemplateGenerationsInput();
            input.isPreview = false;
            input.additionalConfig = new ConnectApi.EinsteinLlmAdditionalConfigInput();
            input.additionalConfig.applicationName = 'PromptBuilderPreview';
            Map<String, ConnectApi.WrappedValue> vals = new Map<String, ConnectApi.WrappedValue>();
            ConnectApi.WrappedValue f = new ConnectApi.WrappedValue();
            f.value = facts;
            ConnectApi.WrappedValue t = new ConnectApi.WrappedValue();
            t.value = task;
            vals.put('Input:ProspectFacts', f);
            vals.put('Input:Task', t);
            input.inputParams = vals;
            ConnectApi.EinsteinPromptTemplateGenerationsRepresentation out =
                ConnectApi.EinsteinLLM.generateMessagesForPromptTemplate(TEMPLATE, input);
            if (out == null || out.generations == null || out.generations.isEmpty()) {
                return null;
            }
            return out.generations[0].text;
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN, 'Prospect_Call_Assistant failed: ' + e.getMessage());
            return null;
        }
    }

    @TestVisible
    private static CallPlan parsePlan(String raw) {
        try {
            Integer a = raw.indexOf('{');
            Integer b = raw.lastIndexOf('}');
            if (a < 0 || b <= a) {
                return null;
            }
            Map<String, Object> m = (Map<String, Object>) JSON.deserializeUntyped(raw.substring(a, b + 1));
            CallPlan plan = new CallPlan();
            plan.headline = (String) m.get('headline');
            plan.opener = (String) m.get('opener');
            plan.nextStep = (String) m.get('nextStep');
            for (Object o : (List<Object>) m.get('talkAbout')) {
                plan.talkAbout.add(String.valueOf(o));
            }
            for (Object o : (List<Object>) m.get('avoid')) {
                plan.avoid.add(String.valueOf(o));
            }
            if (plan.talkAbout.isEmpty() || plan.avoid.isEmpty() || String.isBlank(plan.opener)) {
                return null;
            }
            plan.source = 'Agentforce';
            return plan;
        } catch (Exception e) {
            return null;
        }
    }

    @TestVisible
    private static void score(Prospect p) {
        p.csatPoints = Integer.valueOf(Math.round(p.csat / 5 * 20));
        p.npsPoints = Integer.valueOf(Math.round(Decimal.valueOf(p.nps) / 10 * 20));
        p.interestPoints = Integer.valueOf(Math.round(Math.min(p.productsInterested.size(), 3) / 3.0 * 25));
        p.engagementPoints = Integer.valueOf(Math.round(Math.min(p.interactions.size(), 5) / 5.0 * 20));
        Decimal fresh = 1 - Decimal.valueOf(p.daysSinceContact) / 60;
        if (fresh < 0) {
            fresh = 0;
        }
        p.recencyPoints = Integer.valueOf(Math.round(fresh * 15));
        p.score = p.csatPoints + p.npsPoints + p.interestPoints + p.engagementPoints + p.recencyPoints;
        p.priority = p.score >= HIGH_THRESHOLD ? 'High' : (p.score >= MEDIUM_THRESHOLD ? 'Medium' : 'Low');
    }

    public static final Integer FIT_DEFAULT_BASE = 25;
    public static final Integer FIT_INTEREST_BONUS = 12;

    /**
     * Product fit likelihood, 5 to 95. Illustrative rules, not a trained model:
     *   historical attach rate of the product in the industry (ProspectIndustryData.baseRates)
     *   + satisfaction + NPS + recency of contact + breadth of products held (purchasing pattern)
     *   + a bonus when the prospect has already asked about the product.
     * A score is stored for every product in the industry catalog they do not own, so the App Builder override
     * for the suggested product can be scored without another server call.
     */
    @TestVisible
    private static void fit(Prospect p, String rateKey) {
        Map<String, Integer> base = ProspectIndustryData.baseRates(rateKey);
        Integer sentiment = Integer.valueOf(Math.round((p.csat - 3.5) * 8));
        Integer nps = (p.nps - 7) * 2;
        Integer recency = p.daysSinceContact <= 7 ? 5 : (p.daysSinceContact <= 21 ? 2 : (p.daysSinceContact <= 45 ? 0 : -6));
        Integer held = Math.min(p.productsOwned.size(), 4) * 2;
        Integer adjust = sentiment + nps + recency + held;
        p.fitFactors = new List<String>{
            'Satisfaction (CSAT ' + p.csat + '): ' + signed(sentiment),
            'Loyalty (NPS ' + p.nps + '): ' + signed(nps),
            'Last contact ' + p.daysSinceContact + ' days ago: ' + signed(recency),
            'Products held (' + p.productsOwned.size() + '): ' + signed(held)
        };
        p.fitBase = new Map<String, Integer>();
        p.fitScores = new Map<String, Integer>();
        Set<String> interested = new Set<String>(p.productsInterested);
        for (String product : base.keySet()) {
            if (!p.productsOwned.contains(product)) {
                p.fitBase.put(product, base.get(product));
            }
        }
        if (!String.isBlank(p.productFit) && !p.fitBase.containsKey(p.productFit) && !p.productsOwned.contains(p.productFit)) {
            p.fitBase.put(p.productFit, FIT_DEFAULT_BASE);
        }
        for (String product : p.fitBase.keySet()) {
            Integer total = p.fitBase.get(product) + adjust + (interested.contains(product) ? FIT_INTEREST_BONUS : 0);
            p.fitScores.put(product, Math.max(5, Math.min(95, total)));
        }
    }

    private static String signed(Integer n) {
        return (n >= 0 ? '+' : '') + n;
    }

    @TestVisible
    private static CallPlan buildPlan(Prospect p) {
        CallPlan plan = new CallPlan();
        String first = p.contactName.substringBefore(' ');
        plan.headline = p.priority + ' priority, score ' + p.score + '. ' + p.company + ' with ' + p.contactName + ', ' + p.title + '.';
        Interaction last = p.interactions.isEmpty() ? null : p.interactions[0];

        // Opener tuned to sentiment.
        if (p.csat < 3.5 || p.nps <= 6) {
            plan.opener = 'Hi ' + first + ', I wanted to check in on how things are going with ' + firstOf(p.productsOwned, 'your current setup')
                + ' before I share anything new. What would make the biggest difference for your team right now?';
        } else {
            plan.opener = 'Hi ' + first + ', thanks for the time last ' + (last == null ? 'time' : last.channel.toLowerCase())
                + '. You mentioned ' + (last == null ? 'a few priorities' : last.summary.toLowerCase().left(90)) + '. I have a couple of ideas on that.';
        }

        // Talking points.
        if (!p.productsInterested.isEmpty()) {
            plan.talkAbout.add('Lead with ' + p.productsInterested[0] + ', the product they have shown the most interest in. Tie it to ' + firstOf(p.productsOwned, 'their current process') + ' so it feels like an extension, not a rip and replace.');
        }
        if (p.productsInterested.size() > 1) {
            plan.talkAbout.add('Park ' + p.productsInterested[1] + ' as the second topic. Raise it only if the first lands.');
        }
        if (last != null) {
            plan.talkAbout.add('Reference the ' + last.channel.toLowerCase() + ' on ' + last.when_x + ': ' + last.summary);
        }
        if (p.csat >= 4.2 && p.nps >= 9) {
            plan.talkAbout.add('Sentiment is strong (CSAT ' + p.csat + ', NPS ' + p.nps + '). Ask for an introduction or a reference once the main topic is settled.');
        } else if (p.csat < 3.5 || p.nps <= 6) {
            plan.talkAbout.add('Acknowledge the service experience first (CSAT ' + p.csat + ', NPS ' + p.nps + '). Listen, restate, and offer an owner for any open issue before selling.');
        } else {
            plan.talkAbout.add('Sentiment is steady (CSAT ' + p.csat + ', NPS ' + p.nps + '). Reinforce value delivered by ' + firstOf(p.productsOwned, 'the current solution') + ' with one concrete outcome.');
        }
        if (p.employees != null && p.employees >= 500) {
            plan.talkAbout.add('At ' + p.employees + ' employees, raise multi-entity payroll, compliance and reporting needs.');
        } else if (p.employees != null && p.employees > 0) {
            plan.talkAbout.add('At ' + p.employees + ' employees, keep it simple: time saved on payroll and onboarding.');
        }
        if (!String.isBlank(p.productFit)) {
            plan.talkAbout.add('Product fit potential: ' + p.productFit + (p.fitScores.containsKey(p.productFit) ? ' (' + p.fitScores.get(p.productFit) + '% estimated likelihood)' : '') + '. They do not have it yet and it connects to what they already use.');
        }

        // What not to discuss.
        for (String s : p.sensitiveTopics) {
            plan.avoid.add(s);
        }
        for (String owned : p.productsOwned) {
            plan.avoid.add('Do not pitch ' + owned + ' again, they already own it.');
        }
        if (p.csat < 3.5) {
            plan.avoid.add('Do not lead with pricing or an upsell until the service concern is acknowledged.');
        }
        if (p.nps <= 6) {
            plan.avoid.add('Do not ask for a referral, review or case study. Their NPS answer says they are not ready to advocate.');
        }
        if (p.daysSinceContact <= 3) {
            plan.avoid.add('Do not repeat the ask from the last touch, it was ' + p.daysSinceContact + ' day(s) ago. Move the conversation forward.');
        }
        plan.avoid.add('Do not bring up competitors unless ' + first + ' does.');

        plan.nextStep = p.priority == 'High'
            ? 'Book a working session or demo within 7 days and send the calendar hold before hanging up.'
            : 'Agree one small next step, such as a follow-up email or a 20 minute discovery call.';
        return plan;
    }

    private static String firstOf(List<String> items, String fallback) {
        return items.isEmpty() ? fallback : items[0];
    }

    // ---- illustrative seed data ----

    private static Prospect mk(String id, String company, String contact, String title, String phone, Integer employees,
                               Decimal csat, Integer nps, Integer days, String notes) {
        Prospect p = new Prospect();
        p.id = id; p.company = company; p.contactName = contact; p.title = title; p.phone = phone;
        p.employees = employees; p.csat = csat; p.nps = nps; p.daysSinceContact = days; p.meetingNotes = notes;
        return p;
    }

    private static List<Prospect> seed() {
        List<Prospect> out = new List<Prospect>();

        Prospect a = mk('P-001', 'Velocity Financial Group', 'Lauren Bailey', 'Chief Financial Officer', '+16782660186', 1850, 4.7, 9, 4,
            'Lauren confirmed the Q1 payroll consolidation across 6 entities. Time and Attendance pilot went well in two depots. As CFO she owns the budget and wants an ROI summary before the board meeting.');
        a.productsOwned = new List<String>{ 'Workforce Now' };
        a.productsInterested = new List<String>{ 'Time and Attendance', 'Talent Management', 'Benefits Administration' };
        a.productFit = 'Retirement Services';
        a.interactions = new List<Interaction>{
            new Interaction('Nov 30', 'Meeting', 'Reviewed pilot results at two depots and agreed on an ROI summary for the board'),
            new Interaction('Nov 22', 'Email', 'Sent the multi-entity payroll consolidation overview'),
            new Interaction('Nov 14', 'Call', 'Discovery on shift scheduling and overtime rules'),
            new Interaction('Nov 03', 'Webinar', 'Attended the workforce compliance webinar')
        };
        a.sensitiveTopics = new List<String>{ 'Do not discuss the October payroll tax filing correction, it was resolved but Lauren is still sensitive about it.' };
        out.add(a);

        Prospect b = mk('P-002', 'Brightwave Dental Group', 'Marcus Lee', 'Practice Administrator', '+14155550102', 240, 4.4, 8, 9,
            'Marcus wants to move off spreadsheets for onboarding new hygienists. Asked about state compliance for multi-location payroll. Prefers short emails with a single ask.');
        b.productsOwned = new List<String>{ 'RUN Powered by ADP' };
        b.productsInterested = new List<String>{ 'Benefits Administration', 'HR Compliance Assist' };
        b.productFit = 'Time and Attendance';
        b.interactions = new List<Interaction>{
            new Interaction('Nov 25', 'Call', 'Walked through onboarding workflow and state compliance'),
            new Interaction('Nov 12', 'Email', 'Shared the multi-location payroll checklist'),
            new Interaction('Oct 29', 'Meeting', 'Intro with the practice owner')
        };
        b.sensitiveTopics = new List<String>{ 'Do not mention the owner stepping back, it is not public.' };
        out.add(b);

        Prospect c = mk('P-003', 'Cedar Ridge Manufacturing', 'Priya Natarajan', 'Director of HR', '+14155550103', 920, 3.1, 5, 2,
            'Priya raised two late payroll corrections in November and asked for a named service contact. Still evaluating a competing HCM suite for 2027. Open to a Talent Management demo only after service issues are addressed.');
        c.productsOwned = new List<String>{ 'Workforce Now', 'Payroll Services' };
        c.productsInterested = new List<String>{ 'Talent Management' };
        c.productFit = 'Analytics and Insights';
        c.interactions = new List<Interaction>{
            new Interaction('Dec 01', 'Case', 'Escalated late payroll correction, awaiting resolution'),
            new Interaction('Nov 19', 'Call', 'Raised a second correction and asked for a named service contact'),
            new Interaction('Nov 05', 'Email', 'Requested an invoice breakdown')
        };
        c.sensitiveTopics = new List<String>{ 'Do not discuss pricing or contract renewal, a billing dispute is open.', 'Do not promise a fix date for the open case, route to the service owner.' };
        out.add(c);

        Prospect d = mk('P-004', 'Northfield Credit Union', 'Elena Brooks', 'Chief People Officer', '+14155550104', 610, 4.1, 8, 14,
            'Elena is building the 2027 HR roadmap and wants a single employee record across payroll and benefits. Compliance and audit trail are board-level priorities.');
        d.productsOwned = new List<String>{ 'Workforce Now', 'Benefits Administration' };
        d.productsInterested = new List<String>{ 'Talent Management', 'Analytics and Insights' };
        d.productFit = 'Retirement Services';
        d.interactions = new List<Interaction>{
            new Interaction('Nov 20', 'Meeting', 'Roadmap workshop on a single employee record'),
            new Interaction('Nov 06', 'Email', 'Sent the audit trail overview'),
            new Interaction('Oct 24', 'Call', 'Checked in on benefits open enrollment')
        };
        out.add(d);

        Prospect e = mk('P-005', 'Summit Staffing Partners', 'Tom Alvarez', 'Operations Director', '+14155550105', 3400, 3.8, 7, 21,
            'Tom needs high-volume onboarding and fast, accurate payroll for temp workers across 12 states. Interested in a PEO model but not ready to commit.');
        e.productsOwned = new List<String>{ 'Payroll Services' };
        e.productsInterested = new List<String>{ 'TotalSource PEO', 'Time and Attendance' };
        e.productFit = 'Benefits Administration';
        e.interactions = new List<Interaction>{
            new Interaction('Nov 13', 'Call', 'Discussed PEO model and multi-state compliance'),
            new Interaction('Oct 30', 'Email', 'Shared the temp-worker onboarding case study')
        };
        e.sensitiveTopics = new List<String>{ 'Do not discuss co-employment liability in detail, route to the PEO specialist.' };
        out.add(e);

        Prospect f = mk('P-006', 'Lakeshore Hospitality', 'Grace Okafor', 'Controller', '+14155550106', 380, 4.0, 7, 33,
            'Grace asked about tip reporting and seasonal hiring. Quiet since the webinar, timing depends on the new fiscal year.');
        f.productsOwned = new List<String>{ 'RUN Powered by ADP' };
        f.productsInterested = new List<String>{ 'Time and Attendance' };
        f.productFit = 'HR Compliance Assist';
        f.interactions = new List<Interaction>{
            new Interaction('Oct 31', 'Webinar', 'Attended the seasonal hiring webinar'),
            new Interaction('Oct 08', 'Email', 'Sent the tip reporting guide')
        };
        out.add(f);

        Prospect g = mk('P-007', 'Pinecrest Veterinary Clinics', 'Sam Rivera', 'Office Manager', '+14155550107', 85, 3.4, 6, 47,
            'Sam is cost-conscious and compares ADP to a local payroll provider. No decision maker identified yet.');
        g.productsOwned = new List<String>();
        g.productsInterested = new List<String>{ 'RUN Powered by ADP' };
        g.productFit = 'Time and Attendance';
        g.interactions = new List<Interaction>{
            new Interaction('Oct 17', 'Call', 'Introductory call, asked for a price comparison')
        };
        g.sensitiveTopics = new List<String>{ 'Do not quote pricing against the local provider on this call.' };
        out.add(g);

        Prospect h = mk('P-008', 'Redstone Construction', 'Jordan Pike', 'Finance Manager', '+14155550108', 150, 2.8, 4, 58,
            'Jordan was frustrated by a missed certified payroll deadline last quarter. Prefers email and has not returned the last two calls.');
        h.productsOwned = new List<String>{ 'Payroll Services' };
        h.productsInterested = new List<String>();
        h.productFit = 'Time and Attendance';
        h.interactions = new List<Interaction>{
            new Interaction('Oct 06', 'Case', 'Missed certified payroll deadline, resolved with credit')
        };
        h.sensitiveTopics = new List<String>{ 'Do not reference the missed certified payroll deadline unless Jordan raises it.' };
        out.add(h);

        Prospect i = mk('P-009', 'Harborview Logistics', 'Marisol Vega', 'Director of Total Rewards', '+14155550109', 1850, 3.9, 7, 21,
            'Marisol is reviewing benefits administration options ahead of open enrollment and asked how it connects to the payroll data Harborview already runs. She wants a side by side with her current broker before involving the CFO.');
        i.productsOwned = new List<String>{ 'Workforce Now' };
        i.productsInterested = new List<String>{ 'Benefits Administration', 'Retirement Services' };
        i.productFit = 'Time and Attendance';
        i.interactions = new List<Interaction>{
            new Interaction('Nov 13', 'Call', 'Discussed open enrollment timing and the benefits data feed from payroll'),
            new Interaction('Nov 05', 'Email', 'Sent the benefits administration overview and a broker comparison template'),
            new Interaction('Oct 21', 'Webinar', 'Attended the open enrollment readiness webinar')
        };
        i.sensitiveTopics = new List<String>{ 'Do not discuss pricing against her current broker until she has shared the contract terms.' };
        out.add(i);

        return out;
    }
}
