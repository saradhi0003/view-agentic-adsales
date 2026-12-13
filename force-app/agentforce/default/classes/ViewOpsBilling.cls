/**
 * Billing and Reconciliation specialist for the View Sales Assistant orchestrator.
 * Reads invoice, payment and credit_memo through ViewEngineData: invoice and payment status, days
 * late, and whether a credit memo exists.
 *
 * Money guardrail: every amount is reported exactly as it was issued in the feed. Nothing is summed,
 * netted, credited or commissioned here. The billing and commission action (ViewBillingCommission) is
 * not built and needs Raghu's OK first. Days late is date arithmetic, not money.
 */
public with sharing class ViewOpsBilling {
    static final Set<String> PAID = new Set<String>{ 'paid', 'settled', 'closed' };
    static final List<String> INVOICE_COLUMNS = new List<String>{
        'view_key',
        'insertion_order_key',
        'bill_to_account_key',
        'erp_invoice_id',
        'invoice_date',
        'due_date',
        'amount',
        'net_due',
        'disputed',
        'billing_basis',
        'status'
    };

    public class Req {
        @InvocableVariable(label='Invoice key' description='Invoice View key, e.g. INV0101. Give this or the account key.')
        public String invoiceKey;
        @InvocableVariable(label='Account key' description='Bill-to account key, e.g. A007. Used when no invoice key is given.')
        public String accountKey;
        @InvocableVariable(label='As-of date' description='Days late is measured against this date. Defaults to today.')
        public Date asOfDate;
    }

    public class Res {
        @InvocableVariable public Boolean found;
        @InvocableVariable public String invoiceKey;
        @InvocableVariable public String erpInvoiceId;
        @InvocableVariable public String invoiceStatus;
        @InvocableVariable(description='Amount as issued on the invoice') public Decimal invoiceAmount;
        @InvocableVariable(description='Net due as issued on the invoice') public Decimal netDue;
        @InvocableVariable public Date invoiceDate;
        @InvocableVariable public Date dueDate;
        @InvocableVariable public Boolean disputed;
        @InvocableVariable public Boolean paid;
        @InvocableVariable public Date paymentDate;
        @InvocableVariable(description='Payment amount as received') public Decimal paymentAmount;
        @InvocableVariable public String paymentMethod;
        @InvocableVariable public Integer daysLate;
        @InvocableVariable public Integer creditMemoCount;
        @InvocableVariable public String creditMemoReasons;
        @InvocableVariable public Integer invoicesRead;
        @InvocableVariable public Integer openInvoiceCount;
        @InvocableVariable(description='paid, open, overdue or disputed') public String collectionState;
        @InvocableVariable public String summary;
        @InvocableVariable public String sources;
        @InvocableVariable public String moneyNote;
    }

    @InvocableMethod(
        label='View Ops Billing'
        description='Billing and reconciliation specialist: invoice, payment and credit memo status with days late. Reports amounts as issued and computes no new money.'
        category='View'
    )
    public static List<Res> check(List<Req> reqs) {
        List<Res> out = new List<Res>();
        for (Req r : reqs) {
            out.add(one(r));
        }
        return out;
    }

    public static Res one(Req r) {
        Res res = new Res();
        res.found = false;
        res.paid = false;
        res.disputed = false;
        res.creditMemoCount = 0;
        res.invoicesRead = 0;
        res.openInvoiceCount = 0;
        res.sources = ViewEngineData.sourceNote(
            new List<String>{ ViewEngineData.INVOICE, ViewEngineData.PAYMENT, ViewEngineData.CREDIT_MEMO }
        );
        res.moneyNote =
            'Amounts are reported as issued on the invoice, payment and credit memo. Nothing is summed, netted, ' +
            'credited or commissioned here: the billing and commission action is not built and needs Raghu OK.';
        if (r == null || (String.isBlank(r.invoiceKey) && String.isBlank(r.accountKey))) {
            res.collectionState = 'unknown';
            res.summary = 'Name the invoice key or the account to check billing.';
            return res;
        }
        Date asOf = r.asOfDate == null ? Date.today() : r.asOfDate;

        Map<String, String> filters = String.isNotBlank(r.invoiceKey)
            ? new Map<String, String>{ 'view_key' => r.invoiceKey }
            : new Map<String, String>{ 'bill_to_account_key' => r.accountKey };
        Date latestInvoiceDate = null;
        for (ViewEngineData.Row row : ViewEngineData.fetch(ViewEngineData.INVOICE, INVOICE_COLUMNS, filters, 200)) {
            res.invoicesRead++;
            res.found = true;
            String status = row.str('status');
            Boolean rowPaid = String.isNotBlank(status) && PAID.contains(status.trim().toLowerCase());
            if (!rowPaid) {
                res.openInvoiceCount++;
            }
            Date invoiceDate = row.dt('invoice_date');
            if (latestInvoiceDate != null && invoiceDate != null && invoiceDate < latestInvoiceDate) {
                continue;
            }
            latestInvoiceDate = invoiceDate;
            res.invoiceKey = row.str('view_key');
            res.erpInvoiceId = row.str('erp_invoice_id');
            res.invoiceStatus = status;
            res.invoiceAmount = row.dec('amount');
            res.netDue = row.dec('net_due');
            res.invoiceDate = invoiceDate;
            res.dueDate = row.dt('due_date');
            res.disputed = row.flag('disputed');
            res.paid = rowPaid;
        }
        if (!res.found) {
            res.collectionState = 'unknown';
            res.summary =
                'No invoice found for ' +
                (String.isNotBlank(r.invoiceKey) ? 'invoice ' + r.invoiceKey : 'account ' + r.accountKey) +
                ' in the billing feed. ' +
                res.moneyNote;
            return res;
        }

        readPayment(res);
        readCreditMemos(res);
        res.daysLate = daysLate(res, asOf);
        res.collectionState = collectionState(res);
        res.summary = summary(res, asOf);
        return res;
    }

    static void readPayment(Res res) {
        if (String.isBlank(res.invoiceKey)) {
            return;
        }
        Date latest = null;
        for (ViewEngineData.Row row : ViewEngineData.fetch(
            ViewEngineData.PAYMENT,
            new List<String>{ 'view_key', 'invoice_key', 'payment_date', 'amount', 'method', 'days_late' },
            new Map<String, String>{ 'invoice_key' => res.invoiceKey },
            100
        )) {
            Date paidOn = row.dt('payment_date');
            if (latest != null && paidOn != null && paidOn < latest) {
                continue;
            }
            latest = paidOn;
            res.paymentDate = paidOn;
            res.paymentAmount = row.dec('amount');
            res.paymentMethod = row.str('method');
            Integer late = row.intg('days_late');
            if (late != null) {
                res.daysLate = late;
            }
            res.paid = true;
        }
    }

    static void readCreditMemos(Res res) {
        if (String.isBlank(res.invoiceKey)) {
            return;
        }
        List<String> reasons = new List<String>();
        for (ViewEngineData.Row row : ViewEngineData.fetch(
            ViewEngineData.CREDIT_MEMO,
            new List<String>{ 'view_key', 'invoice_key', 'reason', 'amount' },
            new Map<String, String>{ 'invoice_key' => res.invoiceKey },
            50
        )) {
            res.creditMemoCount++;
            if (reasons.size() < 5) {
                reasons.add(
                    row.str('view_key') +
                    ': ' +
                    (row.str('reason') == null ? 'no reason recorded' : row.str('reason')) +
                    (row.dec('amount') == null ? '' : ' for ' + cents(row.dec('amount')) + ' as issued')
                );
            }
        }
        res.creditMemoReasons = reasons.isEmpty() ? 'none' : String.join(reasons, '; ');
    }

    /** Days late comes from the payment feed when present, otherwise from the due date. Date maths only. */
    static Integer daysLate(Res res, Date asOf) {
        if (res.daysLate != null) {
            return res.daysLate;
        }
        if (res.paid || res.dueDate == null || res.dueDate >= asOf) {
            return 0;
        }
        return res.dueDate.daysBetween(asOf);
    }

    static String collectionState(Res res) {
        if (res.disputed == true) {
            return 'disputed';
        }
        if (res.paid == true) {
            return 'paid';
        }
        return res.daysLate != null && res.daysLate > 0 ? 'overdue' : 'open';
    }

    static String summary(Res res, Date asOf) {
        String s =
            'Invoice ' +
            res.invoiceKey +
            (String.isBlank(res.erpInvoiceId) ? '' : ' (ERP ' + res.erpInvoiceId + ')') +
            ': status ' +
            (res.invoiceStatus == null ? 'unrecorded' : res.invoiceStatus) +
            ', amount as issued ' +
            (res.invoiceAmount == null ? 'unrecorded' : cents(res.invoiceAmount)) +
            (res.dueDate == null ? '' : ', due ' + res.dueDate.format()) +
            '. ';
        s += res.paid == true
            ? 'Paid' + (res.paymentDate == null ? '' : ' on ' + res.paymentDate.format()) +
              (res.daysLate != null && res.daysLate > 0 ? ', ' + res.daysLate + ' day(s) late' : ', on time') + '. '
            : 'Not paid as of ' + asOf.format() + (res.daysLate > 0 ? ', ' + res.daysLate + ' day(s) past due' : '') + '. ';
        if (res.disputed == true) {
            s += 'Flagged disputed. ';
        }
        if (res.creditMemoCount > 0) {
            s += res.creditMemoCount + ' credit memo(s): ' + res.creditMemoReasons + '. ';
        }
        if (res.invoicesRead > 1) {
            s += res.invoicesRead + ' invoices read for this account, ' + res.openInvoiceCount + ' not paid. ';
        }
        return s + 'Collection state: ' + res.collectionState + '. ' + res.moneyNote;
    }

    /**
     * Display only: Data 360 stores issued amounts as high-precision numbers (112723.330000000001746...),
     * so the summary text shows them to the cent. The Decimal output fields keep the value exactly as read.
     */
    @TestVisible
    static String cents(Decimal amount) {
        return amount == null ? 'unrecorded' : String.valueOf(amount.setScale(2, RoundingMode.HALF_UP));
    }
}
