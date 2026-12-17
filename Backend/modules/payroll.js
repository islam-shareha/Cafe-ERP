function r2(n) {
    return Number((Number(n) || 0).toFixed(2));
}

export function normalizeCycle(monthInput, yearInput, fallbackDateStr = null) {
    const ref = fallbackDateStr ? new Date(fallbackDateStr) : new Date();
    const validRef = Number.isNaN(ref.getTime()) ? new Date() : ref;
    const mRaw = parseInt(monthInput, 10);
    const yRaw = parseInt(yearInput, 10);
    const month = Number.isInteger(mRaw) && mRaw >= 1 && mRaw <= 12 ? mRaw : (validRef.getMonth() + 1);
    const year = Number.isInteger(yRaw) && yRaw >= 2000 && yRaw <= 2100 ? yRaw : validRef.getFullYear();
    return { year, month };
}

export function computePayrollSummary(baseSalaryRaw, transactions = []) {
    const baseSalary = r2(baseSalaryRaw);
    let totalAdvances = 0;
    let totalBonuses = 0;
    let totalDeductions = 0;
    let totalSalaryPayments = 0;

    for (const tx of transactions) {
        const amt = Number(tx?.amount) || 0;
        switch (tx?.type) {
            case 'advance':
                totalAdvances += amt;
                break;
            case 'bonus':
                totalBonuses += amt;
                break;
            case 'deduction':
                totalDeductions += amt;
                break;
            case 'salary':
                totalSalaryPayments += amt;
                break;
        }
    }

    totalAdvances = r2(totalAdvances);
    totalBonuses = r2(totalBonuses);
    totalDeductions = r2(totalDeductions);
    totalSalaryPayments = r2(totalSalaryPayments);

    const netSalaryDue = r2(baseSalary + totalBonuses - totalDeductions);
    const totalPaid = r2(totalAdvances + totalSalaryPayments);
    const remainingSalary = r2(netSalaryDue - totalPaid);
    const isSettled = remainingSalary <= 0.01;

    return {
        baseSalary,
        totalAdvances,
        totalBonuses,
        totalDeductions,
        totalSalaryPayments,
        netSalaryDue,
        totalPaid,
        remainingSalary,
        isSettled,
    };
}

export function validatePayrollPayment(summary, type, amount) {
    const amt = Number(amount);
    if (!Number.isFinite(amt) || amt <= 0) {
        return { ok: false, error: 'المبلغ غير صحيح' };
    }
    if (type === 'salary' || type === 'advance') {
        if (summary.isSettled) {
            return { ok: false, error: 'راتب هذا الشهر تم تسويته بالكامل بالفعل' };
        }
        if (amt > summary.remainingSalary + 0.01) {
            return {
                ok: false,
                error: `المبلغ (${amt.toFixed(2)}) أكبر من الراتب المتبقي المستحق (${Math.max(0, summary.remainingSalary).toFixed(2)})`,
            };
        }
    }
    return { ok: true };
}

export async function getEmployeePayrollDetails(db, tenantId, staffId, monthInput, yearInput) {
    const empRes = await db.query(
        `SELECT id, name, role, phone, salary::float, salary_type as "salaryType", status
         FROM staff
         WHERE tenant_id = $1 AND id = $2`,
        [tenantId, staffId]
    );
    if (empRes.rows.length === 0) return null;

    const employee = empRes.rows[0];
    const { year, month } = normalizeCycle(monthInput, yearInput);

    const txRes = await db.query(
        `SELECT id, staff_id as "staffId", type, amount::float,
                TO_CHAR(date, 'YYYY-MM-DD') as date,
                COALESCE(cycle_year, EXTRACT(YEAR FROM date)::int) as "cycleYear",
                COALESCE(cycle_month, EXTRACT(MONTH FROM date)::int) as "cycleMonth",
                notes, created_at as "createdAt"
         FROM staff_transactions
         WHERE tenant_id = $1 AND staff_id = $2
           AND COALESCE(cycle_year, EXTRACT(YEAR FROM date)::int) = $3
           AND COALESCE(cycle_month, EXTRACT(MONTH FROM date)::int) = $4
         ORDER BY date DESC, id DESC`,
        [tenantId, staffId, year, month]
    );

    const summary = computePayrollSummary(employee.salary, txRes.rows);
    return {
        employee,
        cycle: { year, month },
        summary: { year, month, ...summary },
        transactions: txRes.rows,
    };
}
