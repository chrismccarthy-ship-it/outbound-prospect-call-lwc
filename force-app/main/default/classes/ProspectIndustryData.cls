/**
 * Illustrative prospect lists for the industry scenarios of the Prospect Call List.
 * Every company, person and number here is made up (phones use the 555-01xx fictional range), except that
 * Lauren Bailey keeps the demo test number so a live softphone call works in every scenario.
 * Lauren Bailey and Larry Baxter are the first two rows of every industry.
 *
 * One prospect per line:
 *   company | contact | title | employees (0 for an individual) | csat | nps | daysSinceContact
 *   | owned;owned | interested;interested | product fit potential | sensitive topic (may be blank)
 *   | when:channel:summary~when:channel:summary | meeting notes
 * Do not use the pipe, tilde or semicolon characters inside a value. Scores are calculated by the controller.
 */
public with sharing class ProspectIndustryData {

    public static final String DEFAULT_LABEL = 'Default';
    public static final String LAUREN_PHONE = '+16782660186';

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
        Integer n = 0;
        for (String line : lines(INDUSTRIES[idx])) {
            n++;
            String phone = n == 1 ? LAUREN_PHONE : '+1415555' + String.valueOf(120 + idx * 6 + n).leftPad(4, '0');
            out.add(parse(line, INDUSTRIES[idx], 'I' + String.valueOf(idx + 1).leftPad(2, '0') + '-' + String.valueOf(n).leftPad(2, '0'), phone));
        }
        return out;
    }

    /**
     * Illustrative historical attach rates: the percent of comparable customers in the industry who took the product.
     * Not real data. Used by the product fit likelihood in ProspectCallListController.fit().
     */
    public static Map<String, Integer> baseRates(String industry) {
        Map<String, Integer> out = new Map<String, Integer>();
        String raw = '';
        if (industry == 'Retail Banking') {
            raw = 'Checking=60;Savings=55;Credit Card=38;CD=24;Debit Card=50;Auto Loan=18;Mortgage=12;HELOC=15;Overdraft Protection=30;Rewards Credit Card=34;High-Yield Savings=40;Mortgage Refinance=14;Personal Loan=17;Student Loan Refinance=13;Money Market=22';
        } else if (industry == 'Commercial Banking') {
            raw = 'Business Checking=70;Business Savings=45;Business Credit Card=42;Line of Credit=33;Equipment Financing=22;Commercial Real Estate Loan=12;Merchant Services=36;Treasury Management=28;SBA Loan=14;Positive Pay=31;ACH and Wire Origination=38;Commercial Mortgage=13;Corporate Card=29;Foreign Exchange=18;Sweep Account=21';
        } else if (industry == 'Asset Management') {
            raw = 'Mutual Funds=45;ETFs=40;Separately Managed Account=20;Institutional Money Market Fund=35;Target-Date Funds=30;Fixed Income Fund=33;401(k) Plan Services=15;Private Equity Fund=12;Private Credit=16;ESG Funds=24;Direct Indexing=14;Liability-Driven Investing=18;Multi-Asset Strategy=22';
        } else if (industry == 'Wealth Management') {
            raw = 'IRA=55;Roth IRA=42;401(k)=38;Money Market Account=35;Brokerage Account=48;529 Plan=20;Managed Portfolio=30;Trust=14;Roth Conversion=26;Trust and Estate Planning=19;Private Banking=15;Securities-Backed Line of Credit=17;Donor-Advised Fund=13;Annuity=18;Long-Term Care=16';
        } else if (industry == 'Financial Advisors') {
            raw = 'Brokerage Account=46;IRA=50;Roth IRA=40;401(k) Rollover=34;529 Plan=22;Term Life=32;Fixed Annuity=15;Savings=30;Financial Plan=44;Roth Conversion=25;Variable Annuity=11;Long-Term Care=14;Disability Insurance=20;Managed Portfolio=28;Retirement Income Plan=24';
        } else if (industry == 'Insurance Brokerages') {
            raw = 'General Liability=70;Commercial Property=55;Workers\' Compensation=50;Commercial Auto=40;Group Health=35;Cyber Liability=34;Umbrella=28;D&O=18;EPLI=22;Employee Benefits Package=30;Key Person Life=11;Surety Bond=15;Risk Management Program=20';
        } else if (industry == 'Insurance Agents') {
            raw = 'Auto=65;Homeowners=55;Renters=35;Term Life=28;Umbrella=24;Pet=15;Whole Life=14;Multi-Policy Bundle=42;Flood=18;Disability=12;Small Business Owner Policy=13;Identity Theft Protection=19';
        } else if (industry == 'Insurance Carriers') {
            raw = 'Auto Policy=60;Homeowners Policy=52;Term Life=26;Whole Life=14;Group Health=30;Annuity=13;Disability=15;Umbrella=24;Long-Term Care=12;Usage-Based Auto=27;Final Expense=11;Fixed Indexed Annuity=10;Bundled Policies=40';
        } else if (industry == 'Wealth Advisors') {
            raw = 'IRA=52;Roth IRA=40;401(k)=35;Money Market Account=33;Brokerage Account=46;Managed Account=32;Life Insurance=25;Trust Services=14;Securities-Backed Lending=16;Donor-Advised Fund=14;Tax-Loss Harvesting=27;Annuity=15;Estate Planning=22';
        } else if (industry == 'Tax Advisors') {
            raw = 'Individual Tax Return=75;Business Tax Return=40;Bookkeeping=30;Payroll Service=22;Quarterly Estimated Tax=35;Sales Tax Filing=25;Tax Planning=38;Audit Defense=18;S-Corp Election=15;Estate and Gift Tax=12;Cost Segregation Study=10;R&D Credit=9;Retirement Plan Setup=17';
        } else if (industry == DEFAULT_LABEL) {
            raw = 'Workforce Now=40;RUN Powered by ADP=38;Payroll Services=45;Time and Attendance=36;Talent Management=28;Benefits Administration=32;Retirement Services=24;Analytics and Insights=20;HR Compliance Assist=22;TotalSource PEO=12';
        }
        for (String pair : raw.split(';')) {
            Integer i = pair.lastIndexOf('=');
            if (i > 0) {
                out.put(pair.substring(0, i), Integer.valueOf(pair.substring(i + 1)));
            }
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
        p.productFit = f[9].trim();
        p.sensitiveTopics = String.isBlank(f[10]) ? new List<String>() : new List<String>{ f[10].trim() };
        for (String raw : f[11].split('~')) {
            List<String> parts = raw.split(':', 3);
            if (parts.size() == 3) {
                p.interactions.add(new ProspectCallListController.Interaction(parts[0].trim(), parts[1].trim(), parts[2].trim()));
            }
        }
        p.meetingNotes = f[12].trim();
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
                'Bailey Household|Lauren Bailey|Checking and card customer, 8 years|0|4.7|9|4|Checking;Savings;Credit Card|Rewards Credit Card;Mortgage Refinance|HELOC|Do not discuss the disputed card charge from October, it was resolved.|Dec 02:Branch visit:Asked about refinancing and current rates~Nov 20:Mobile chat:Checked her savings rate|Lauren is looking at a refinance and wants to see how her savings and card rewards fit with it.',
                'Baxter Household|Larry Baxter|Checking and auto loan customer|0|4.5|9|6|Checking;Debit Card;Auto Loan|High-Yield Savings;CD|Money Market|Do not mention the late auto payment from the spring.|Dec 01:Call:Asked about CD rates for a house fund~Nov 18:Email:Opened the savings promotion|Larry is saving for a down payment and wants a safe place for it with a fixed rate.',
                'Webb Household|Marcus Webb|Homeowner with a mortgage|0|4.2|8|9|Checking;Mortgage;Credit Card|HELOC;Personal Loan|Savings||Nov 27:Call:Asked about a kitchen remodel loan~Nov 12:Email:Opened the HELOC offer|Marcus is planning a remodel and is comparing a HELOC with a personal loan.',
                'Nair Household|Priya Nair|Young professional, new customer|0|3.9|7|15|Checking;Debit Card|Rewards Credit Card;Student Loan Refinance|High-Yield Savings|Do not mention the declined credit application from last year.|Nov 21:Mobile chat:Asked how to set up direct deposit~Nov 05:Email:Opened the welcome offer|Priya is new to the bank and wants a first card and a way to pay down student loans.',
                'Mendez Household|Carlos Mendez|Retiree, long-time saver|0|4.4|9|11|Savings;Checking;Debit Card|CD;Money Market|Credit Card||Nov 24:Branch visit:Asked about laddering CDs~Nov 08:Call:Confirmed his address for statements|Carlos prefers the branch, keeps cash safe and wants predictable income from his savings.',
                'Doyle Household|Hannah Doyle|Student and first car owner|0|3.1|5|44|Checking;Overdraft Protection|Auto Loan;Credit Card|Savings|Do not make promises about waiving overdraft fees.|Oct 18:Mobile chat:Asked about an overdraft fee~Oct 02:Email:Opened a student account reminder|Hannah is price sensitive and had a fee dispute, so start by listening.'
            };
        }
        if (industry == 'Commercial Banking') {
            return new List<String>{
                'Velocity Financial Group|Lauren Bailey|Chief Financial Officer|1850|4.7|9|4|Business Checking;Treasury Management;Business Credit Card|SBA Loan;Positive Pay|Foreign Exchange|Do not discuss the October wire correction, it was resolved but Lauren is still sensitive about it.|Dec 02:Meeting:Reviewed treasury workflows across six entities~Nov 21:Email:Sent the fraud prevention overview|Lauren wants fraud controls on outgoing payments and one dashboard across entities before year end.',
                'Baxter Mechanical Supply|Larry Baxter|Owner|140|4.5|9|6|Business Checking;Line of Credit;Merchant Services|Equipment Financing;ACH and Wire Origination|Commercial Mortgage|Do not mention the delayed line renewal in March.|Dec 01:Call:Discussed financing a new delivery truck~Nov 17:Email:Sent the equipment financing options|Larry is buying a truck and wants to pay suppliers by ACH instead of checks.',
                'Cedar Point Construction|Maria Gonzales|Controller|230|4.1|8|10|Business Checking;Business Credit Card|Line of Credit;Sweep Account|Treasury Management||Nov 26:Call:Asked about covering a seasonal cash gap~Nov 11:Email:Opened the line of credit offer|Maria needs working capital between project payments.',
                'Northwind Dental Partners|Dr. Paul Singh|Managing Partner|85|3.9|7|19|Business Checking;Merchant Services|Commercial Mortgage;Corporate Card|Business Savings||Nov 15:Meeting:Looked at financing a second office~Oct 30:Email:Sent the practice lending guide|Dr. Singh is buying a building for a second location.',
                'Bright Orchard Foods|Ellen Park|Finance Director|310|3.6|6|27|Business Checking;Equipment Financing;Business Savings|Foreign Exchange;Corporate Card|Positive Pay|Do not discuss the equipment payment extension from last year.|Nov 06:Call:Asked about paying suppliers in euros~Oct 22:Email:Sent the foreign exchange overview|Ellen starts importing in January and wants predictable exchange rates.',
                'Sable Creek Landscaping|Tom Ruiz|Owner|45|2.9|4|55|Business Checking;Business Savings|Business Credit Card;SBA Loan|Merchant Services|Do not offer pricing against the current bank on this call.|Sep 25:Call:Left voicemail about the card offer~Sep 09:Email:Sent the small business lending guide|Tom is lightly engaged and a small card is the right first step.'
            };
        }
        if (industry == 'Asset Management') {
            return new List<String>{
                'Velocity Financial Group Pension|Lauren Bailey|Treasurer|0|4.7|9|4|Institutional Money Market Fund;Fixed Income Fund;Separately Managed Account|Private Credit;Liability-Driven Investing|Direct Indexing|Do not discuss the October rebalancing error, it was corrected.|Dec 02:Meeting:Reviewed the pension funded status and duration gap~Nov 20:Email:Sent the liability-driven investing paper|Lauren wants to reduce interest rate risk in the pension and reviews it with the board each quarter.',
                'Baxter Family Foundation|Larry Baxter|Chief Investment Officer|0|4.5|9|6|Mutual Funds;ETFs;Fixed Income Fund|ESG Funds;Private Equity Fund|Target-Date Funds|Do not mention the underperformance of the energy fund.|Dec 01:Call:Discussed moving part of the endowment to ESG strategies~Nov 16:Email:Sent the sustainable investing overview|Larry is updating the foundation investment policy to include ESG screens.',
                'Redfern County Retirement Board|Janice Cho|Executive Director|0|4.2|8|10|Separately Managed Account;Fixed Income Fund|Private Credit;Multi-Asset Strategy|Target-Date Funds||Nov 24:Meeting:Presented to the investment committee~Nov 09:Email:Sent the private credit white paper|Janice needs committee approval and wants plain language comparisons.',
                'Lakeland University Endowment|Dr. Aaron Feld|Treasurer|0|3.9|7|18|Mutual Funds;Institutional Money Market Fund|Private Equity Fund;Direct Indexing|ETFs||Nov 14:Call:Asked about co-investment minimums~Oct 29:Email:Sent the alternatives overview|Aaron wants to raise the alternatives target but is cost sensitive.',
                'Summit Teachers Plan|Rosa Delgado|Chief Financial Officer|0|3.5|6|30|Target-Date Funds;Mutual Funds|Multi-Asset Strategy;ESG Funds|Fixed Income Fund|Do not discuss the fee review from last year.|Oct 24:Meeting:Reviewed the default fund lineup~Oct 08:Email:Sent the glide path comparison|Rosa is reviewing fees and the default option for members.',
                'Harbor Light Insurance Reserves|Kevin Brandt|Investment Officer|0|2.8|4|58|Fixed Income Fund;Mutual Funds|Liability-Driven Investing|Institutional Money Market Fund|Do not bring up the manager transition unless Kevin does.|Sep 18:Call:Short call, asked to revisit in the new year~Sep 02:Email:Sent a market update|Kevin is not ready to change managers and wants a lighter touch.'
            };
        }
        if (industry == 'Wealth Management') {
            return new List<String>{
                'Bailey Household|Lauren Bailey|Client for 6 years, retirement planning|0|4.7|9|4|IRA;401(k);Money Market Account|Roth Conversion;Trust and Estate Planning|Securities-Backed Line of Credit|Do not discuss the market decline in October, she is still concerned about it.|Dec 02:Meeting:Reviewed retirement income and a Roth conversion~Nov 20:Email:Sent the estate planning checklist|Lauren wants to convert part of her IRA to a Roth this year and begin an estate plan.',
                'Baxter Household|Larry Baxter|Business owner, preparing to sell|0|4.5|9|6|Brokerage Account;Managed Portfolio;Money Market Account|Private Banking;Donor-Advised Fund|Trust|Do not mention the valuation of his company, it is confidential.|Dec 01:Call:Discussed what to do with sale proceeds~Nov 17:Email:Sent the charitable giving guide|Larry expects a liquidity event and wants a plan for taxes and giving.',
                'Okafor Household|Grace Okafor|Physician, high income|0|4.2|8|9|401(k);Roth IRA;529 Plan|Annuity;Long-Term Care|Managed Portfolio||Nov 27:Meeting:Reviewed college savings and disability coverage~Nov 13:Email:Sent the annuity overview|Grace maxes out her retirement accounts and is looking at guaranteed income.',
                'Lindqvist Household|Erik Lindqvist|Executive, stock compensation|0|3.9|7|20|Brokerage Account;IRA|Roth Conversion;Donor-Advised Fund|Trust|Do not discuss his employer stock restrictions on this call.|Nov 12:Call:Asked about selling shares in a tax efficient way~Oct 28:Email:Sent the concentrated stock guide|Erik holds a lot of employer stock and wants to diversify without a large tax bill.',
                'Moreno Household|Sofia Moreno|Recently retired teacher|0|4.0|8|14|IRA;Money Market Account|Annuity;Long-Term Care|401(k)||Nov 22:Meeting:Reviewed rolling over a pension payout~Nov 07:Email:Sent the rollover checklist|Sofia needs steady income and is uneasy about market swings.',
                'Whitaker Household|Dennis Whitaker|Widower, inherited assets|0|3.2|5|46|Money Market Account;Brokerage Account|Trust and Estate Planning|IRA|Do not discuss his late wife or the settlement of the estate unless he raises it.|Oct 15:Call:Left voicemail~Oct 01:Email:Sent a condolence note and a point of contact|Dennis is not ready for planning conversations, so keep the contact gentle and light.'
            };
        }
        if (industry == 'Financial Advisors') {
            return new List<String>{
                'Bailey Household|Lauren Bailey|Client, mid-career saver|0|4.7|9|4|401(k) Rollover;IRA;Savings|Financial Plan;Roth Conversion|Managed Portfolio|Do not discuss the market decline in October.|Dec 02:Meeting:Walked through a retirement projection~Nov 20:Email:Sent the Roth conversion worksheet|Lauren wants to know if she is on track and whether to convert some of her IRA.',
                'Baxter Household|Larry Baxter|Client, growing family|0|4.5|9|6|Term Life;529 Plan;Brokerage Account|Disability Insurance;Financial Plan|Roth IRA|Do not mention the lapse of his old life policy.|Dec 01:Call:Asked about income protection~Nov 18:Email:Opened the disability coverage guide|Larry wants his family protected if he cannot work and is comparing options.',
                'Hughes Household|Priya Hughes|Client, pre-retiree|0|4.2|8|8|IRA;Brokerage Account;Fixed Annuity|Retirement Income Plan;Long-Term Care|Roth IRA||Nov 28:Meeting:Mapped income sources for age 62~Nov 14:Email:Sent the Social Security timing guide|Priya plans to retire in three years and wants a paycheck plan.',
                'Okoye Household|Chidi Okoye|Client, new to investing|0|3.8|7|17|Savings;401(k) Rollover|Managed Portfolio;Financial Plan|IRA|Do not compare his results with the market on this call.|Nov 17:Call:Asked how to invest an inheritance~Nov 01:Email:Sent the investing basics guide|Chidi inherited a modest sum and is nervous about losing it.',
                'Vance Household|Caroline Vance|Client, small business owner|0|3.5|6|29|Brokerage Account;Term Life|Variable Annuity;Retirement Income Plan|Disability Insurance||Oct 26:Meeting:Reviewed business succession questions~Oct 10:Email:Sent the owner retirement guide|Caroline has most of her wealth in her business and needs a plan outside it.',
                'Reyes Household|Mateo Reyes|Client, early career|0|2.9|4|52|Savings;Brokerage Account|Roth IRA|Term Life|Do not push insurance until he has an emergency fund.|Sep 22:Call:Left voicemail~Sep 06:Email:Sent a getting started checklist|Mateo has not replied since signing up, so keep the next touch short.'
            };
        }
        if (industry == 'Insurance Brokerages') {
            return new List<String>{
                'Velocity Financial Group|Lauren Bailey|Chief Financial Officer|1850|4.7|9|4|General Liability;Group Health;Cyber Liability|D&O;Employee Benefits Package|Umbrella|Do not discuss the cyber incident from October, it was contained and resolved.|Dec 02:Meeting:Reviewed renewal terms across six entities~Nov 21:Email:Sent the D&O market update|Lauren wants broader management liability coverage ahead of the January renewal.',
                'Baxter Mechanical Supply|Larry Baxter|Owner|140|4.5|9|6|Commercial Property;Workers\' Compensation;Commercial Auto|Key Person Life;Surety Bond|Cyber Liability|Do not mention the claim from last winter.|Dec 01:Call:Asked about bonding for a municipal contract~Nov 17:Email:Sent the surety bond checklist|Larry is bidding on a city project that requires a surety bond.',
                'Cedar Point Construction|Maria Gonzales|Controller|230|4.1|8|10|General Liability;Workers\' Compensation;Commercial Auto|Surety Bond;Risk Management Program|Umbrella||Nov 26:Call:Reviewed experience modification score~Nov 11:Email:Sent the safety program overview|Maria wants to lower workers compensation cost through a safety program.',
                'Northwind Dental Partners|Dr. Paul Singh|Managing Partner|85|3.9|7|19|Commercial Property;General Liability|Employee Benefits Package;Cyber Liability|Workers\' Compensation||Nov 15:Meeting:Reviewed coverage for a second office~Oct 30:Email:Sent the cyber coverage overview|Dr. Singh is opening a second office and wants benefits for a growing team.',
                'Bright Orchard Foods|Ellen Park|Finance Director|310|3.6|6|27|General Liability;Commercial Auto;Group Health|EPLI;Umbrella|Cyber Liability|Do not discuss the product recall claim.|Nov 06:Call:Asked about employment practices coverage~Oct 22:Email:Sent the EPLI overview|Ellen is hiring quickly and is concerned about employment claims.',
                'Sable Creek Landscaping|Tom Ruiz|Owner|45|2.9|4|55|General Liability;Commercial Property|Workers\' Compensation;Commercial Auto|Group Health|Do not quote against the current broker on this call.|Sep 25:Call:Left voicemail~Sep 09:Email:Sent the small business coverage guide|Tom is lightly engaged and needs a simple comparison.'
            };
        }
        if (industry == 'Insurance Agents') {
            return new List<String>{
                'Bailey Household|Lauren Bailey|Auto and home customer, 7 years|0|4.7|9|4|Auto;Homeowners;Term Life|Multi-Policy Bundle;Flood|Umbrella|Do not discuss the hail claim from October, it was settled but she is still frustrated.|Dec 02:Call:Asked about flood coverage after a storm warning~Nov 20:Email:Opened the bundle discount offer|Lauren wants flood coverage and to see if bundling lowers her premium.',
                'Baxter Household|Larry Baxter|Auto and renters customer|0|4.5|9|6|Auto;Renters|Whole Life;Multi-Policy Bundle|Term Life|Do not bring up the at-fault accident from last year.|Dec 01:Call:Asked about life insurance after buying a home~Nov 16:Email:Sent the life insurance guide|Larry is closing on a house and needs homeowners and life coverage.',
                'Ng Household|Wendy Ng|Homeowner, new parent|0|4.2|8|9|Homeowners;Auto|Whole Life;Disability|Term Life||Nov 27:Meeting:Reviewed coverage after a new baby~Nov 13:Email:Opened the family protection guide|Wendy wants life insurance now that she has a child.',
                'Foster Household|Derek Foster|Small business owner|0|3.9|7|18|Auto;Homeowners|Small Business Owner Policy;Umbrella|Term Life|Do not discuss his business revenue.|Nov 14:Call:Asked about covering a home office~Oct 29:Email:Sent the business policy overview|Derek works from home and needs business coverage.',
                'Amato Household|Gina Amato|Renter, first policy|0|3.5|6|33|Renters;Auto|Identity Theft Protection;Multi-Policy Bundle|Pet||Oct 21:Mobile chat:Asked about adding a pet~Oct 05:Email:Opened the bundle offer|Gina is price sensitive and just adopted a dog.',
                'Patel Household|Raj Patel|Retiree, long-time customer|0|3.0|5|50|Homeowners;Auto|Umbrella|Whole Life|Do not discuss the premium increase last renewal.|Sep 17:Call:Asked about the renewal premium~Sep 01:Email:Sent a rate review summary|Raj was unhappy about a premium increase, so lead with a rate review.'
            };
        }
        if (industry == 'Insurance Carriers') {
            return new List<String>{
                'Bailey Household|Lauren Bailey|Policyholder, auto and home|0|4.7|9|4|Auto Policy;Homeowners Policy;Term Life|Bundled Policies;Usage-Based Auto|Umbrella|Do not discuss the hail claim from October, it was settled but she is still frustrated.|Dec 02:Mobile app:Asked about a safe driver discount~Nov 20:Email:Opened the bundle offer|Lauren wants a lower premium and likes the idea of a safe driver program.',
                'Baxter Household|Larry Baxter|Policyholder, auto and disability|0|4.5|9|6|Auto Policy;Disability|Whole Life;Long-Term Care|Annuity|Do not mention the claim processing delay in the summer.|Dec 01:Call:Asked about permanent life coverage~Nov 17:Email:Opened the life insurance guide|Larry is thinking about long-term care and permanent life together.',
                'Okonkwo Household|Ada Okonkwo|Policyholder, group health|0|4.2|8|9|Group Health;Term Life|Long-Term Care;Fixed Indexed Annuity|Disability||Nov 25:Call:Asked about retirement income options~Nov 10:Email:Sent the annuity overview|Ada is in her fifties and wants guaranteed income in retirement.',
                'Schmidt Household|Karl Schmidt|Policyholder, whole life|0|3.9|7|21|Whole Life;Homeowners Policy|Final Expense;Umbrella|Long-Term Care|Do not mention the loan against his policy.|Nov 11:Call:Asked about the policy cash value~Oct 27:Email:Sent a policy statement|Karl is in his seventies and thinking about covering final costs.',
                'Delgado Household|Rosa Delgado|Policyholder, new auto|0|3.5|6|32|Auto Policy;Term Life|Bundled Policies;Usage-Based Auto|Homeowners Policy||Oct 22:Mobile app:Compared rates after a move~Oct 06:Email:Opened the bundle offer|Rosa recently bought a home and may bundle.',
                'Kim Household|Dan Kim|Policyholder, lapsed life|0|2.8|4|60|Auto Policy;Group Health|Usage-Based Auto|Term Life|Do not push life coverage until the lapse is explained.|Sep 14:Call:Questioned a premium notice~Aug 30:Email:Sent a reinstatement notice|Dan let a policy lapse and is not engaged right now.'
            };
        }
        if (industry == 'Wealth Advisors') {
            return new List<String>{
                'Bailey Household|Lauren Bailey|Client for 5 years, executive|0|4.7|9|4|IRA;401(k);Managed Account|Tax-Loss Harvesting;Estate Planning|Donor-Advised Fund|Do not discuss the market decline in October.|Dec 02:Meeting:Reviewed year-end tax moves~Nov 20:Email:Sent the tax-loss harvesting summary|Lauren wants to offset gains before year end and start estate planning.',
                'Baxter Household|Larry Baxter|Client, business owner|0|4.5|9|6|Brokerage Account;Money Market Account;Life Insurance|Securities-Backed Lending;Trust Services|Annuity|Do not mention the value of his business.|Dec 01:Call:Asked about borrowing against his portfolio~Nov 17:Email:Sent the lending options|Larry wants to fund a business purchase without selling investments.',
                'Hassan Household|Layla Hassan|Client, dual income|0|4.2|8|8|Roth IRA;401(k);Brokerage Account|Donor-Advised Fund;Tax-Loss Harvesting|Managed Account||Nov 27:Meeting:Reviewed charitable giving~Nov 12:Email:Sent the donor-advised fund guide|Layla gives every year and wants a more tax efficient way to do it.',
                'Brooks Household|Walter Brooks|Client, retired engineer|0|3.9|7|16|IRA;Money Market Account|Annuity;Estate Planning|Life Insurance||Nov 18:Call:Asked about leaving assets to grandchildren~Nov 03:Email:Sent the estate planning checklist|Walter wants to protect assets for his grandchildren.',
                'Costa Household|Elena Costa|Client, recent inheritance|0|3.5|6|28|Money Market Account;Brokerage Account|Trust Services;Managed Account|IRA|Do not discuss the details of the inheritance with others on the call.|Oct 24:Meeting:Reviewed investing the inheritance~Oct 09:Email:Sent the investment policy draft|Elena is cautious and has not decided how much to invest.',
                'Lund Household|Peter Lund|Client, semi-retired|0|2.8|4|56|IRA;Brokerage Account|Annuity|Money Market Account|Do not pitch while he is deciding on a move.|Sep 19:Call:Asked to revisit after his move~Sep 03:Email:Sent a market update|Peter is distracted by a relocation and wants a lighter touch.'
            };
        }
        if (industry == 'Tax Advisors') {
            return new List<String>{
                'Bailey Household|Lauren Bailey|Client for 5 years, executive|0|4.7|9|4|Individual Tax Return;Quarterly Estimated Tax|Tax Planning;Estate and Gift Tax|Retirement Plan Setup|Do not discuss the penalty from the late estimate in April, it was abated.|Dec 02:Meeting:Reviewed year-end tax moves and equity compensation~Nov 20:Email:Sent the year-end planning checklist|Lauren wants to reduce this year bill and plan gifts to family.',
                'Baxter Mechanical Supply|Larry Baxter|Owner|140|4.5|9|6|Business Tax Return;Bookkeeping;Payroll Service|S-Corp Election;Cost Segregation Study|R&D Credit|Do not mention the amended return from last year.|Dec 01:Call:Asked about switching to an S corporation~Nov 17:Email:Sent the entity comparison|Larry wants to cut self-employment tax and has a new building to depreciate.',
                'Okafor Household|Grace Okafor|Physician, rental properties|0|4.2|8|9|Individual Tax Return;Quarterly Estimated Tax|Cost Segregation Study;Tax Planning|Sales Tax Filing||Nov 26:Meeting:Reviewed rental property depreciation~Nov 12:Email:Sent the cost segregation overview|Grace owns two rentals and wants to speed up depreciation.',
                'Brightside Bakery|Hector Alvarez|Owner|22|3.9|7|15|Business Tax Return;Sales Tax Filing|Payroll Service;Audit Defense|Bookkeeping|Do not discuss the sales tax notice from last year.|Nov 19:Call:Asked about handling payroll in house~Nov 04:Email:Sent the payroll service overview|Hector is hiring his first employees and worries about payroll taxes.',
                'Kowalski Household|Anna Kowalski|Freelancer, new client|0|3.5|6|30|Individual Tax Return;Bookkeeping|Tax Planning;Retirement Plan Setup|Quarterly Estimated Tax||Oct 25:Meeting:Intro on self-employed taxes~Oct 10:Email:Sent the estimated tax calendar|Anna is new to self-employment and wants to avoid underpayment penalties.',
                'Shaw Consulting|Neil Shaw|Owner|6|2.8|4|62|Individual Tax Return;Bookkeeping|Audit Defense|Business Tax Return|Do not discuss the notice he received, a specialist will handle it.|Sep 13:Call:Asked about an IRS letter~Aug 27:Email:Sent a document checklist|Neil received an IRS letter and is anxious, so route to the audit defense team.'
            };
        }
        return new List<String>();
    }
}
