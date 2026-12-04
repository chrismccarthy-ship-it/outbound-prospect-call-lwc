/**
 * Illustrative prospect lists for the industry scenarios of the Prospect Call List.
 * Every company, person and number here is made up (phones use the 555-01xx fictional range).
 *
 * One prospect per line:
 *   company | contact | title | employees | csat | nps | daysSinceContact | owned;owned | interested;interested
 *   | sensitive topic (may be blank) | when:channel:summary~when:channel:summary | meeting notes
 * Do not use the pipe, tilde or semicolon characters inside a value. Scores are calculated by the controller.
 */
public with sharing class ProspectIndustryData {

    public static final String DEFAULT_LABEL = 'Default';

    /** The picklist labels, in display order. Keep in step with the datasource in prospectCallList.js-meta.xml. */
    public static final List<String> INDUSTRIES = new List<String>{
        'Retail Banking', 'Commercial Banking', 'Asset Management', 'Wealth Management', 'Financial Advisors',
        'Insurance Brokerages', 'Insurance Agents', 'Insurance Carriers', 'Wealth Advisors', 'Tax Advisors'
    };

    /** True when the label names one of the industry scenarios. Blank or Default means the original sample list. */
    public static Boolean isIndustry(String industry) {
        return indexOf(industry) >= 0;
    }

    public static List<ProspectCallListController.Prospect> rows(String industry) {
        Integer idx = indexOf(industry);
        List<ProspectCallListController.Prospect> out = new List<ProspectCallListController.Prospect>();
        if (idx < 0) {
            return out;
        }
        List<String> lines = lines(INDUSTRIES[idx]);
        Integer n = 0;
        for (String line : lines) {
            n++;
            out.add(parse(line, INDUSTRIES[idx], 'I' + String.valueOf(idx + 1).leftPad(2, '0') + '-' + String.valueOf(n).leftPad(2, '0'),
                '+1415555' + String.valueOf(120 + idx * 6 + n).leftPad(4, '0')));
        }
        return out;
    }

    private static Integer indexOf(String industry) {
        if (String.isBlank(industry)) {
            return -1;
        }
        String key = industry.trim().toLowerCase();
        for (Integer i = 0; i < INDUSTRIES.size(); i++) {
            if (INDUSTRIES[i].toLowerCase() == key) {
                return i;
            }
        }
        return -1;
    }

    @TestVisible
    private static ProspectCallListController.Prospect parse(String line, String industry, String id, String phone) {
        List<String> f = line.split('\\|', -1);
        ProspectCallListController.Prospect p = new ProspectCallListController.Prospect();
        p.id = id;
        p.industry = industry;
        p.phone = phone;
        p.company = f[0].trim();
        p.contactName = f[1].trim();
        p.title = f[2].trim();
        p.employees = Integer.valueOf(f[3].trim());
        p.csat = Decimal.valueOf(f[4].trim());
        p.nps = Integer.valueOf(f[5].trim());
        p.daysSinceContact = Integer.valueOf(f[6].trim());
        p.productsOwned = items(f[7]);
        p.productsInterested = items(f[8]);
        p.sensitiveTopics = String.isBlank(f[9]) ? new List<String>() : new List<String>{ f[9].trim() };
        for (String raw : f[10].split('~')) {
            List<String> parts = raw.split(':', 3);
            if (parts.size() == 3) {
                p.interactions.add(new ProspectCallListController.Interaction(parts[0].trim(), parts[1].trim(), parts[2].trim()));
            }
        }
        p.meetingNotes = f[11].trim();
        return p;
    }

    private static List<String> items(String raw) {
        List<String> out = new List<String>();
        for (String s : raw.split(';')) {
            if (!String.isBlank(s)) {
                out.add(s.trim());
            }
        }
        return out;
    }

    private static List<String> lines(String industry) {
        if (industry == 'Retail Banking') {
            return new List<String>{
                'Harbor Federal Savings|Dana Whitfield|Chief HR Officer|4200|4.6|9|3|Workforce Now;Benefits Administration|Time and Attendance;Talent Management|Do not discuss the branch consolidation plan, it is not announced.|Dec 02:Meeting:Reviewed teller scheduling and overtime reporting across 140 branches~Nov 20:Email:Sent the retail workforce compliance overview|Dana wants one system for teller scheduling and a clean overtime audit trail ahead of the regulator exam.',
                'Maple Street Community Bank|Rob Castillo|VP Operations|780|4.2|8|8|Run Powered by ADP|Benefits Administration;Retirement Services||Nov 27:Call:Walked through open enrollment for part time tellers~Nov 12:Webinar:Attended the community bank benefits webinar|Rob is moving off spreadsheets for benefits and wants a simple 401(k) option for part time staff.',
                'Lakeview Credit Union|Tanya Brooks|Chief People Officer|610|4.1|8|14|Workforce Now|Talent Management;Analytics and Reporting||Nov 19:Meeting:Discussed onboarding for seasonal member service reps~Nov 04:Email:Sent the turnover benchmarking report|Tanya is worried about teller turnover and wants onboarding and learning tied to the first 90 days.',
                'Pioneer Trust Bank|Greg Ostrow|Director of Compensation|1350|3.6|7|21|Workforce Now;Time and Attendance|Compliance Services;Analytics and Reporting|Do not mention the pay equity audit finding from last year.|Nov 10:Call:Reviewed wage and hour rules for call center staff~Oct 28:Email:Shared the pay transparency checklist|Greg is preparing for new pay transparency rules in two states and needs reporting by role and branch.',
                'Cardinal Digital Bank|Mei Tanaka|Head of Talent|290|4.4|9|5|Run Powered by ADP|Talent Management;Recruiting||Dec 01:Chat:Asked about hiring 40 contact center agents by January~Nov 15:Email:Sent the high volume recruiting overview|Mei is scaling a digital only bank and needs fast hiring and onboarding for remote agents.',
                'Redwood Savings and Loan|Carl Ibarra|Controller|130|2.9|5|52|Run Powered by ADP|Benefits Administration|Do not reference the late payroll in March unless Carl raises it.|Oct 14:Call:Follow up on the March payroll delay, left voicemail~Sep 30:Email:Sent a service recovery summary|Carl has had service issues and is not ready for a new pitch, so the goal is to rebuild trust.'
            };
        }
        if (industry == 'Commercial Banking') {
            return new List<String>{
                'Meridian Commercial Bank|Patricia Nolan|EVP Human Resources|5200|4.7|9|2|Workforce Now;Benefits Administration|Talent Management;Analytics and Reporting||Dec 03:Meeting:Reviewed relationship manager incentive reporting~Nov 21:Email:Sent the multi-entity payroll overview|Patricia wants incentive pay and commission reporting for 600 relationship managers before year end.',
                'Ironbridge Business Bank|Devon Hale|Chief Operating Officer|1900|4.3|8|9|Workforce Now|Time and Attendance;Compliance Services|Do not discuss the pending merger.|Nov 28:Call:Discussed compliance reporting across 11 states~Nov 14:Webinar:Attended the multi-state payroll tax webinar|Devon runs a multi-state operation and wants a single compliance view for payroll tax.',
                'Summit Capital Lending|Aisha Rahman|VP Total Rewards|840|4.0|7|16|Run Powered by ADP;Retirement Services|Benefits Administration;Talent Management||Nov 17:Meeting:Reviewed benefits benchmarking for loan officers~Nov 03:Email:Sent the executive deferred compensation guide|Aisha is rethinking benefits to retain senior loan officers and wants a market comparison.',
                'Clearwater Treasury Services|Hugo Brandt|Finance Director|420|3.8|7|24|Workforce Now|Time and Attendance;Retirement Services||Nov 08:Call:Asked about overtime rules for the payments operations team~Oct 25:Email:Sent the time tracking overview|Hugo needs shift tracking for a 24 hour payments operation.',
                'Granite State Business Credit|Lena Fischer|HR Business Partner|230|4.5|9|6|Run Powered by ADP|Talent Management;Recruiting||Dec 01:Chat:Asked about hiring credit analysts quickly~Nov 18:Email:Sent the recruiting workflow demo|Lena is hiring 25 credit analysts and wants a faster offer to onboarding path.',
                'Bluff Point Equipment Finance|Marc Delgado|Payroll Manager|95|3.0|5|47|Run Powered by ADP|Compliance Services|Do not quote pricing against the current provider on this call.|Oct 15:Call:Discussed state registration for remote hires~Sep 29:Email:Sent the compliance services brochure|Marc runs payroll for a small team and is mostly worried about remote worker tax registration.'
            };
        }
        if (industry == 'Asset Management') {
            return new List<String>{
                'Northstar Asset Management|Elise Hartmann|Chief Human Resources Officer|1450|4.6|9|4|Workforce Now;Benefits Administration|Talent Management;Analytics and Reporting||Dec 02:Meeting:Reviewed carried interest and bonus payroll accuracy~Nov 19:Email:Sent the executive compensation reporting overview|Elise needs accurate bonus and deferred pay processing for portfolio managers and a cleaner year end close.',
                'Crestline Investment Partners|Jamal Foster|Head of People Operations|520|4.3|8|10|Run Powered by ADP|Retirement Services;Compliance Services|Do not discuss the portfolio team departures.|Nov 26:Call:Discussed 401(k) plan administration for a growing firm~Nov 11:Webinar:Attended the retirement plan compliance webinar|Jamal wants one partner for payroll and retirement so the firm stops reconciling two systems.',
                'Ashford Fund Services|Nora Lindgren|Controller|380|3.9|7|18|Workforce Now|Time and Attendance;Benefits Administration||Nov 14:Meeting:Reviewed overtime for the fund accounting team during quarter close~Oct 31:Email:Sent the time and attendance guide|Nora sees heavy overtime at quarter end and wants approvals and reporting by team.',
                'Westbrook Capital Research|Victor Amato|VP Finance|210|4.1|8|12|Run Powered by ADP|Talent Management||Nov 22:Call:Talked about onboarding for junior analysts~Nov 07:Email:Sent the learning management overview|Victor wants structured onboarding for each analyst class.',
                'Silverline Alternatives|Priya Raman|Chief Operating Officer|150|3.5|6|33|Run Powered by ADP|Benefits Administration;Compliance Services|Do not mention the audit of the co-investment vehicle.|Oct 22:Meeting:Intro on multi-state payroll registration for remote staff~Oct 06:Email:Sent the compliance services overview|Priya is cautious and wants a clear view of state obligations before changing anything.',
                'Harlow Index Funds|Sean Mulligan|Office Manager|60|2.8|4|61|Run Powered by ADP|Retirement Services||Sep 18:Call:Short call, asked to revisit next quarter~Aug 30:Email:Sent a retirement plan overview|Sean is not engaged right now and asked for a lighter touch.'
            };
        }
        if (industry == 'Wealth Management') {
            return new List<String>{
                'Sterling Private Wealth|Caroline Vance|Chief People Officer|2300|4.8|10|3|Workforce Now;Benefits Administration|Talent Management;Retirement Services||Dec 03:Meeting:Reviewed advisor onboarding and licensing tracking~Nov 20:Email:Sent the advisor retention benchmarks|Caroline wants advisor onboarding with license and registration tracking in one place.',
                'Oakmont Wealth Partners|Isaac Berman|Director of HR|740|4.4|9|7|Run Powered by ADP|Benefits Administration;Analytics and Reporting||Nov 27:Call:Discussed total rewards for client service associates~Nov 13:Webinar:Attended the financial services workforce webinar|Isaac wants to show associates the full value of their pay and benefits.',
                'Ridgeview Family Office|Helena Park|Chief Operating Officer|95|4.5|9|11|Run Powered by ADP|Retirement Services;Compliance Services|Do not discuss household staff payroll for the principals.|Nov 18:Meeting:Discussed a retirement plan for a small team~Nov 02:Email:Sent the small firm benefits overview|Helena runs a discreet team and wants simple, private payroll and retirement.',
                'Atlas Fiduciary Group|Brian Kessler|VP Operations|510|3.7|7|19|Workforce Now|Time and Attendance;Analytics and Reporting||Nov 09:Call:Reviewed contractor and employee classification~Oct 26:Email:Sent the worker classification guide|Brian is cleaning up contractor classification and wants reporting for the board.',
                'Seabright Trust Company|Rina Okafor|HR Manager|280|3.4|6|36|Run Powered by ADP|Talent Management|Do not promise an implementation date until scoping is done.|Oct 20:Call:Intro on performance management for trust officers~Oct 04:Email:Sent the performance review overview|Rina wants annual reviews online instead of by email, but is early in her search.',
                'Linden Estate Advisors|Gabe Moreno|Office Manager|55|2.9|4|58|Run Powered by ADP|Benefits Administration||Sep 22:Call:Left voicemail about open enrollment~Sep 08:Email:Sent open enrollment reminder|Gabe has not replied in two months, so keep the next touch short and useful.'
            };
        }
        if (industry == 'Financial Advisors') {
            return new List<String>{
                'Pinnacle Financial Advisors|Marissa Cole|Managing Partner|120|4.7|9|2|Run Powered by ADP|Retirement Services;Benefits Administration||Dec 03:Meeting:Compared 401(k) options for the advisory team~Nov 21:Email:Sent the small business retirement guide|Marissa wants a retirement plan her own advisors can recommend with confidence.',
                'Bayside Planning Group|Ken Watanabe|Practice Administrator|65|4.3|8|6|Run Powered by ADP|Talent Management;Recruiting||Nov 29:Call:Asked about hiring two paraplanners~Nov 15:Email:Sent the recruiting overview|Ken is hiring and wants onboarding that gets new paraplanners productive faster.',
                'Evergreen Retirement Advisors|Dolores Price|Owner|40|4.5|10|9|Run Powered by ADP|Benefits Administration||Nov 24:Call:Discussed offering payroll and benefits as a client service~Nov 08:Email:Sent the referral partner overview|Dolores is interested in a referral relationship for her small business clients.',
                'Keystone Financial Planning|Ahmed Siddiqui|Operations Lead|85|3.8|7|20|Run Powered by ADP|Time and Attendance;Compliance Services|Do not discuss the compliance review that closed in the spring.|Nov 11:Call:Reviewed state compliance for a remote advisor in another state~Oct 27:Email:Sent the multi-state registration guide|Ahmed has one remote advisor and wants help with registration and payroll tax.',
                'Clearpath Advisory|Jessica Lund|Office Manager|30|3.6|6|31|Run Powered by ADP|Benefits Administration;Retirement Services||Oct 23:Call:Questions on health benefits for a team of five~Oct 07:Email:Sent small group benefit options|Jessica compares options on price and wants a clear one page summary.',
                'Triad Wealth Solutions|Owen Barrett|Principal|22|2.7|4|66|Run Powered by ADP|Retirement Services|Do not pitch against the incumbent payroll provider on this call.|Sep 12:Call:Short intro, asked to follow up after tax season~Aug 25:Email:Sent a retirement plan overview|Owen is happy with his current provider and only wants light contact.'
            };
        }
        if (industry == 'Insurance Brokerages') {
            return new List<String>{
                'Cornerstone Insurance Brokers|Nadia Petrov|Chief Operating Officer|1650|4.6|9|4|Workforce Now;Benefits Administration|Talent Management;Analytics and Reporting||Dec 02:Meeting:Reviewed licensing and continuing education tracking for 900 producers~Nov 19:Email:Sent the producer onboarding overview|Nadia wants one place to track licenses and continuing education for producers across states.',
                'Westfield Risk Advisors|Trevor Quinn|VP Human Resources|720|4.2|8|8|Run Powered by ADP|Benefits Administration;Compliance Services||Nov 26:Call:Discussed commission payroll for account executives~Nov 12:Webinar:Attended the commission pay webinar|Trevor needs accurate commission payroll with splits between producers.',
                'Brightline Benefits Brokerage|Sofia Alvarez|Director of People|410|4.4|9|5|Run Powered by ADP|Talent Management;Recruiting||Dec 01:Chat:Asked about seasonal hiring for open enrollment~Nov 16:Email:Sent the seasonal hiring guide|Sofia needs to onboard 60 seasonal service reps before open enrollment begins.',
                'Harborline Commercial Insurance|Pete Janssen|Controller|260|3.7|7|22|Workforce Now|Time and Attendance;Analytics and Reporting|Do not discuss the producer defections last quarter.|Nov 07:Call:Reviewed time tracking for claims advocates~Oct 24:Email:Sent the time and attendance guide|Pete wants reporting on service staff hours by client team.',
                'Granville Specialty Brokers|Alicia Brandt|HR Manager|140|3.3|6|39|Run Powered by ADP|Benefits Administration||Oct 19:Call:Intro on benefits administration for a small team~Oct 03:Email:Sent the benefits overview|Alicia is exploring options and is not under time pressure.',
                'Lakeshore Insurance Services|Dmitri Volkov|Office Manager|48|2.8|5|57|Run Powered by ADP|Compliance Services|Do not bring up the late payroll tax notice unless Dmitri does.|Sep 20:Call:Left voicemail~Sep 05:Email:Sent a service follow up|Dmitri had a tax notice last spring and trust needs rebuilding first.'
            };
        }
        if (industry == 'Insurance Agents') {
            return new List<String>{
                'Allied Family Insurance Agency|Rosa Delgado|Agency Principal|42|4.7|10|3|Run Powered by ADP|Retirement Services;Benefits Administration||Dec 03:Meeting:Compared retirement plan options for the agency team~Nov 21:Email:Sent the small business retirement guide|Rosa wants a plan she can also offer to her small business clients.',
                'Heartland Auto and Home Agency|Calvin Reed|Owner|18|4.4|9|7|Run Powered by ADP|Time and Attendance;Compliance Services||Nov 28:Call:Asked about overtime rules for service reps~Nov 14:Email:Sent the wage and hour overview|Calvin is hiring a part time service rep and wants to avoid overtime surprises.',
                'Summit Peak Insurance Group|Tanya Wells|Office Manager|35|4.1|8|13|Run Powered by ADP|Benefits Administration;Talent Management||Nov 20:Call:Discussed health benefits for a team of ten~Nov 05:Email:Sent small group benefit options|Tanya wants simple online enrollment instead of paper forms.',
                'Blue Harbor Agency|Wesley Chung|Agency Owner|27|3.8|7|25|Run Powered by ADP|Recruiting;Compliance Services|Do not discuss the carrier appointment change.|Nov 06:Call:Asked about hiring licensed producers~Oct 23:Email:Sent the recruiting overview|Wesley needs licensed producers and wants help verifying and tracking licenses.',
                'Sunrise Mutual Agency|Janet Osei|Operations Manager|20|3.5|6|40|Run Powered by ADP|Benefits Administration||Oct 16:Call:Light intro on payroll for a five person team~Sep 30:Email:Sent a payroll overview|Janet is satisfied and only wants occasional updates.',
                'Prairie Shield Insurance|Lou Ferrara|Owner|12|2.9|4|63|Run Powered by ADP|Retirement Services|Do not pitch against the local payroll provider.|Sep 10:Call:Declined for now, asked to check back next year~Aug 22:Email:Sent a thank you note|Lou is not interested this year, so protect the relationship.'
            };
        }
        if (industry == 'Insurance Carriers') {
            return new List<String>{
                'Continental Life and Casualty|Margaret Ellison|Chief Human Resources Officer|8400|4.6|9|3|Workforce Now;Benefits Administration;Retirement Services|Talent Management;Analytics and Reporting||Dec 02:Meeting:Reviewed workforce planning for claims and underwriting~Nov 18:Email:Sent the enterprise workforce analytics overview|Margaret wants workforce analytics across claims, underwriting and service, with attrition risk by team.',
                'Beacon Property and Casualty|Raj Malhotra|SVP Operations|5100|4.3|8|9|Workforce Now|Time and Attendance;Compliance Services||Nov 25:Call:Discussed storm response staffing and overtime~Nov 10:Webinar:Attended the catastrophe response workforce webinar|Raj needs fast scheduling and overtime tracking when a storm hits and claims volume spikes.',
                'Atlantic Mutual Group|Cheryl Banks|VP Total Rewards|3600|4.0|7|15|Workforce Now;Benefits Administration|Talent Management;Retirement Services|Do not discuss the reorganization of the claims division.|Nov 19:Meeting:Reviewed pay structure for claims adjusters~Nov 04:Email:Sent the compensation benchmarking report|Cheryl is redesigning the adjuster career path and wants market data.',
                'Pacific Reinsurance Holdings|Tomas Lindqvist|Director of Compliance|900|3.9|7|23|Workforce Now|Compliance Services;Analytics and Reporting||Nov 09:Call:Reviewed multi-country payroll compliance~Oct 26:Email:Sent the global payroll overview|Tomas manages staff in three countries and wants consistent compliance reporting.',
                'Granite Health Insurance|Eva Montoya|Head of Talent|2100|3.6|6|34|Workforce Now|Recruiting;Talent Management||Oct 21:Call:Intro on hiring nurses and clinical reviewers~Oct 06:Email:Sent the healthcare hiring overview|Eva is hiring clinical reviewers and wants a faster pipeline.',
                'Midland Title and Surety|Frank DiMarco|Controller|310|2.8|4|59|Run Powered by ADP|Benefits Administration|Do not reference the earlier billing correction unless Frank raises it.|Sep 15:Call:Left voicemail~Aug 29:Email:Sent a service recovery note|Frank had a billing issue earlier in the year and has not responded since.'
            };
        }
        if (industry == 'Wealth Advisors') {
            return new List<String>{
                'Vantage Wealth Advisors|Olivia Grant|Founder and CEO|75|4.8|10|2|Run Powered by ADP|Retirement Services;Talent Management||Dec 03:Meeting:Reviewed hiring plan for three new advisors~Nov 22:Email:Sent the advisor onboarding guide|Olivia is growing from 6 to 9 advisors and wants onboarding and retirement benefits ready on day one.',
                'Compass Rose Financial|Daniel Ng|Chief Operating Officer|110|4.5|9|5|Run Powered by ADP|Benefits Administration;Analytics and Reporting||Nov 30:Call:Discussed total rewards for associate advisors~Nov 16:Email:Sent the benefits benchmarking report|Daniel wants to show associate advisors a clear picture of pay and benefits.',
                'Highland Private Advisors|Beth Sorensen|Director of Operations|58|4.2|8|10|Run Powered by ADP|Time and Attendance;Compliance Services||Nov 25:Call:Asked about a hybrid work policy and time tracking~Nov 10:Email:Sent the remote work compliance guide|Beth has advisors in two states and wants payroll tax handled for both.',
                'Founders Row Wealth|Marcus Bell|Practice Manager|44|3.9|7|18|Run Powered by ADP|Recruiting;Benefits Administration|Do not discuss the departure of the former lead advisor.|Nov 13:Call:Talked about hiring a client service associate~Oct 30:Email:Sent the recruiting overview|Marcus needs a client service associate and wants a simple hiring workflow.',
                'Willow Creek Advisors|Imani Joseph|Office Manager|26|3.4|6|37|Run Powered by ADP|Benefits Administration||Oct 18:Call:Light intro on payroll for a small team~Oct 02:Email:Sent a payroll overview|Imani is early in her search and wants a plain explanation.',
                'Granite Peak Wealth|Harold Kim|Principal|19|2.7|4|64|Run Powered by ADP|Retirement Services|Do not pitch while the firm is in the middle of a custodian change.|Sep 08:Call:Asked to revisit after the custodian change~Aug 21:Email:Sent a courtesy note|Harold is distracted by a custodian transition and wants a lighter touch.'
            };
        }
        if (industry == 'Tax Advisors') {
            return new List<String>{
                'Meridian Tax and Advisory|Susan Whitaker|Managing Partner|640|4.6|9|3|Workforce Now;Time and Attendance|Talent Management;Analytics and Reporting||Dec 02:Meeting:Reviewed busy season staffing and overtime tracking~Nov 20:Email:Sent the seasonal workforce planning guide|Susan needs to onboard 120 seasonal preparers by January and track hours for each client engagement.',
                'Lakefront CPA Group|Anil Desai|Chief Operating Officer|310|4.3|8|8|Run Powered by ADP|Time and Attendance;Compliance Services||Nov 27:Call:Discussed time tracking by client for billing~Nov 13:Webinar:Attended the professional services time tracking webinar|Anil wants hours captured by client and engagement so billing matches payroll.',
                'Bright Ledger Tax Services|Carmen Ortiz|HR Director|180|4.1|8|12|Run Powered by ADP|Recruiting;Talent Management||Nov 21:Call:Asked about seasonal hiring and onboarding~Nov 06:Email:Sent the seasonal hiring overview|Carmen hires heavily from December to March and wants faster offers and onboarding.',
                'Cypress Tax Resolution|Walter Hughes|Owner|74|3.7|7|20|Run Powered by ADP|Compliance Services;Benefits Administration|Do not discuss the state audit of the firm last year.|Nov 08:Call:Reviewed multi-state payroll tax for remote preparers~Oct 25:Email:Sent the compliance services guide|Walter has remote preparers in four states and is cautious about payroll tax registration.',
                'Fairway Bookkeeping and Tax|Joy Abara|Office Manager|38|3.5|6|35|Run Powered by ADP|Benefits Administration||Oct 20:Call:Light intro on payroll for seasonal staff~Oct 05:Email:Sent a payroll overview|Joy is comparing a few providers and needs a simple price view.',
                'Northgate Tax Prep|Phil Marino|Owner|16|2.9|4|60|Run Powered by ADP|Time and Attendance|Do not pitch during the filing deadline weeks.|Sep 14:Call:Asked to wait until after the filing season~Aug 28:Email:Sent a courtesy note|Phil will not engage until after April, so schedule the follow up for May.'
            };
        }
        return new List<String>();
    }
}
