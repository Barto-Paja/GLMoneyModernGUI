#include "FinanceStore.h"

#include <QDate>
#include <QFile>
#include <QTextStream>
#include <QStringConverter>
#include <QFileInfo>
#include <QLocale>
#include <QSqlError>
#include <QSqlQuery>
#include <QSettings>
#include <QUrl>
#include <QVariantMap>
#include <QUuid>

FinanceStore::FinanceStore(QObject *parent) : QObject(parent),
    m_connectionName(QStringLiteral("glmoney-modern-%1").arg(QUuid::createUuid().toString(QUuid::WithoutBraces)))
{
    m_database = QSqlDatabase::addDatabase(QStringLiteral("QSQLITE"), m_connectionName);
    QSettings settings(QStringLiteral("Barto-Paja"), QStringLiteral("GLMoneyModernGUI"));
    const QString defaultPath = qEnvironmentVariable("GLMONEY_DB_PATH", QStringLiteral("./data_budzet.db"));
    connectDatabase(settings.value(QStringLiteral("database/path"), defaultPath).toString());
}

FinanceStore::~FinanceStore()
{
    m_database.close();
    m_database = QSqlDatabase();
    QSqlDatabase::removeDatabase(m_connectionName);
}

bool FinanceStore::connected() const { return m_schemaReady && m_database.isOpen(); }
QString FinanceStore::status() const { return m_status; }
QString FinanceStore::databasePath() const { return m_databasePath; }

bool FinanceStore::connectDatabase(const QString &path)
{
    const QUrl pathUrl = QUrl::fromUserInput(path);
    const QString candidatePath = pathUrl.isLocalFile() ? pathUrl.toLocalFile() : QFileInfo(path).absoluteFilePath();
    auto fail = [this](const QString &message) {
        m_status = message;
        emit connectedChanged();
        return false;
    };
    if (!QFileInfo::exists(candidatePath))
        return fail(QStringLiteral("Nie znaleziono bazy: %1").arg(candidatePath));

    const QString probeName = m_connectionName + QStringLiteral("-probe");
    bool validSchema = false;
    QString validationError;
    {
        QSqlDatabase probe = QSqlDatabase::addDatabase(QStringLiteral("QSQLITE"), probeName);
        probe.setDatabaseName(candidatePath);
        if (!probe.open()) validationError = probe.lastError().text();
        else {
            QSqlQuery check(probe);
            if (!check.exec(QStringLiteral("SELECT name FROM sqlite_master WHERE type='table'"))) validationError = check.lastError().text();
            else {
                QStringList tables;
                while (check.next()) tables << check.value(0).toString().toLower();
                const QStringList required {QStringLiteral("account"), QStringLiteral("category"), QStringLiteral("subcategory"),
                                            QStringLiteral("member"), QStringLiteral("payee"), QStringLiteral("transaction")};
                validSchema = true;
                for (const QString &table : required) {
                    if (!tables.contains(table)) {
                        validationError = QStringLiteral("Wybrany plik nie zawiera bazy GLMoney (brak tabeli %1).").arg(table);
                        validSchema = false;
                        break;
                    }
                }
            }
        }
        probe.close();
        probe = QSqlDatabase();
    }
    QSqlDatabase::removeDatabase(probeName);
    if (!validSchema) return fail(validationError);

    m_database.close();
    m_database.setDatabaseName(candidatePath);
    if (!m_database.open()) return fail(m_database.lastError().text());
    m_databasePath = candidatePath;
    m_schemaReady = true;
    m_status = QStringLiteral("Połączono z %1").arg(m_databasePath);
    QSettings settings(QStringLiteral("Barto-Paja"), QStringLiteral("GLMoneyModernGUI"));
    settings.setValue(QStringLiteral("database/path"), m_databasePath);
    emit connectedChanged();
    return true;
}

QVariantList FinanceStore::dictionary(const QString &kind, int parentId) const
{
    QVariantList result;
    if (!connected()) return result;
    QString sql;
    if (kind == QStringLiteral("accounts")) sql = QStringLiteral("SELECT account_id AS id, name FROM Account ORDER BY name");
    else if (kind == QStringLiteral("members")) sql = QStringLiteral("SELECT member_id AS id, name FROM Member ORDER BY name");
    else if (kind == QStringLiteral("payees")) sql = QStringLiteral("SELECT p.payee_id AS id, p.name, p.description, p.subcategory_id, p.is_visible, s.name AS subcategory_name "
                                                                        "FROM Payee p LEFT JOIN Subcategory s ON s.subcategory_id=p.subcategory_id WHERE p.is_visible=1 ORDER BY p.name");
    else if (kind == QStringLiteral("payeesAll")) sql = QStringLiteral("SELECT p.payee_id AS id, p.name, p.description, p.subcategory_id, p.is_visible, s.name AS subcategory_name "
                                                                           "FROM Payee p LEFT JOIN Subcategory s ON s.subcategory_id=p.subcategory_id ORDER BY p.is_visible DESC,p.name");
    else if (kind == QStringLiteral("categories")) sql = QStringLiteral("SELECT category_id AS id, name FROM Category ORDER BY name");
    else if (kind == QStringLiteral("subcategories")) sql = QStringLiteral("SELECT subcategory_id AS id, name, category_id AS parentId FROM Subcategory WHERE category_id = :parent ORDER BY name");
    else if (kind == QStringLiteral("subcategoriesAll")) sql = QStringLiteral("SELECT s.subcategory_id AS id, s.name, s.category_id AS parentId, c.name AS category FROM Subcategory s JOIN Category c ON c.category_id=s.category_id ORDER BY c.name,s.name");
    else return result;
    QSqlQuery query(m_database);
    query.prepare(sql);
    if (kind == QStringLiteral("subcategories")) query.bindValue(QStringLiteral(":parent"), parentId);
    if (!query.exec()) return result;
    while (query.next()) {
        QVariantMap item {{QStringLiteral("id"), query.value(QStringLiteral("id"))},
                          {QStringLiteral("name"), query.value(QStringLiteral("name"))}};
        if (kind == QStringLiteral("payees") || kind == QStringLiteral("payeesAll")) {
            item.insert(QStringLiteral("subcategoryId"), query.value(QStringLiteral("subcategory_id")));
            item.insert(QStringLiteral("description"), query.value(QStringLiteral("description")));
            item.insert(QStringLiteral("subcategory"), query.value(QStringLiteral("subcategory_name")));
            item.insert(QStringLiteral("visible"), query.value(QStringLiteral("is_visible")).toBool());
        }
        if (kind == QStringLiteral("subcategories") || kind == QStringLiteral("subcategoriesAll")) item.insert(QStringLiteral("parentId"), query.value(QStringLiteral("parentId")));
        if (kind == QStringLiteral("subcategoriesAll")) item.insert(QStringLiteral("category"), query.value(QStringLiteral("category")));
        result.append(item);
    }
    return result;
}

QVariantMap FinanceStore::payeeDetails(int payeeId) const
{
    QVariantMap result;
    if (!connected() || payeeId <= 0) return result;
    QSqlQuery query(m_database);
    query.prepare(QStringLiteral("SELECT p.payee_id, p.name, p.description, p.subcategory_id, s.category_id, p.is_visible "
                                 "FROM Payee p LEFT JOIN Subcategory s ON s.subcategory_id=p.subcategory_id WHERE p.payee_id=:id"));
    query.bindValue(QStringLiteral(":id"), payeeId);
    if (query.exec() && query.next()) result = QVariantMap {
        {QStringLiteral("id"), query.value(0)}, {QStringLiteral("name"), query.value(1)},
        {QStringLiteral("description"), query.value(2)}, {QStringLiteral("subcategoryId"), query.value(3)},
        {QStringLiteral("categoryId"), query.value(4)}, {QStringLiteral("visible"), query.value(5).toBool()}
    };
    return result;
}

QString FinanceStore::updatePayeeSuggestion(int payeeId, int subcategoryId, bool visible)
{
    if (!connected()) return QStringLiteral("Baza GLMoney nie jest dostępna.");
    if (payeeId <= 0 || subcategoryId <= 0) return QStringLiteral("Wybierz podkategorię.");
    QSqlQuery query(m_database);
    query.prepare(QStringLiteral("UPDATE Payee SET subcategory_id=:subcategory, is_visible=:visible WHERE payee_id=:id"));
    query.bindValue(QStringLiteral(":subcategory"), subcategoryId);
    query.bindValue(QStringLiteral(":visible"), visible ? 1 : 0);
    query.bindValue(QStringLiteral(":id"), payeeId);
    if (!query.exec()) return query.lastError().text();
    if (query.numRowsAffected() == 0) return QStringLiteral("Nie znaleziono kontrahenta.");
    emit dictionariesChanged();
    return QString();
}

QVariantList FinanceStore::transactions(const QString &startDate, const QString &endDate, int accountId) const
{
    QVariantList result;
    if (!connected()) return result;
    QSqlQuery query(m_database);
    query.prepare(QStringLiteral("SELECT t.transaction_id, t.[when], p.name AS payee, t.amount, t.note, a.name AS account, t.acount_id, t.multiplicand, "
                                 "c.name AS category, s.name AS subcategory, m.name AS member "
                                 "FROM [Transaction] t LEFT JOIN Payee p ON p.payee_id=t.payee_id "
                                 "LEFT JOIN Account a ON a.account_id=t.acount_id "
                                 "LEFT JOIN Subcategory s ON s.subcategory_id=t.category_id "
                                 "LEFT JOIN Category c ON c.category_id=s.category_id "
                                 "LEFT JOIN Member m ON m.member_id=t.member_id "
                                 "WHERE date(t.[when]) BETWEEN date(:start) AND date(:end) AND (:account=0 OR t.acount_id=:account) "
                                 "ORDER BY t.[when] DESC, t.transaction_id DESC"));
    query.bindValue(QStringLiteral(":start"), startDate);
    query.bindValue(QStringLiteral(":end"), endDate);
    query.bindValue(QStringLiteral(":account"), accountId);
    if (!query.exec()) { qWarning() << query.lastError(); return result; }
    while (query.next()) {
        const bool income = query.value(QStringLiteral("multiplicand")).toInt() > 0;
        result.append(QVariantMap {
            {QStringLiteral("id"), query.value(QStringLiteral("transaction_id"))},
            {QStringLiteral("date"), query.value(QStringLiteral("when"))},
            {QStringLiteral("payee"), query.value(QStringLiteral("payee"))},
            {QStringLiteral("amount"), query.value(QStringLiteral("amount")).toDouble() * (income ? 1 : -1)},
            {QStringLiteral("note"), query.value(QStringLiteral("note"))},
            {QStringLiteral("account"), query.value(QStringLiteral("account"))},
            {QStringLiteral("accountId"), query.value(QStringLiteral("acount_id"))},
            {QStringLiteral("income"), income},
            {QStringLiteral("category"), query.value(QStringLiteral("category"))},
            {QStringLiteral("subcategory"), query.value(QStringLiteral("subcategory"))},
            {QStringLiteral("member"), query.value(QStringLiteral("member"))}
        });
    }
    return result;
}

QVariantMap FinanceStore::monthlySummary(int year, int month) const
{
    QVariantMap result {{QStringLiteral("income"), 0.0}, {QStringLiteral("expenses"), 0.0}, {QStringLiteral("balance"), 0.0}};
    if (!connected()) return result;
    const QDate first(year, month, 1);
    QSqlQuery query(m_database);
    query.prepare(QStringLiteral("SELECT COALESCE(SUM(CASE WHEN multiplicand > 0 THEN amount ELSE 0 END),0) income, "
                                 "COALESCE(SUM(CASE WHEN multiplicand < 0 THEN amount ELSE 0 END),0) expenses, "
                                 "COALESCE(SUM(amount * multiplicand),0) balance FROM [Transaction] "
                                 "WHERE date([when]) BETWEEN date(:start) AND date(:end)"));
    query.bindValue(QStringLiteral(":start"), first.toString(Qt::ISODate));
    query.bindValue(QStringLiteral(":end"), first.addMonths(1).addDays(-1).toString(Qt::ISODate));
    if (query.exec() && query.next()) {
        result[QStringLiteral("income")] = query.value(QStringLiteral("income"));
        result[QStringLiteral("expenses")] = query.value(QStringLiteral("expenses"));
        result[QStringLiteral("balance")] = query.value(QStringLiteral("balance"));
    }
    return result;
}

QVariantList FinanceStore::expenseBreakdown(const QString &startDate, const QString &endDate) const
{
    QVariantList result;
    if (!connected()) return result;
    QSqlQuery query(m_database);
    query.prepare(QStringLiteral("SELECT c.name category, s.name subcategory, SUM(t.amount) amount FROM [Transaction] t "
                                 "JOIN Subcategory s ON s.subcategory_id=t.category_id JOIN Category c ON c.category_id=s.category_id "
                                 "WHERE t.multiplicand < 0 AND date(t.[when]) BETWEEN date(:start) AND date(:end) "
                                 "GROUP BY c.category_id, s.subcategory_id ORDER BY amount DESC"));
    query.bindValue(QStringLiteral(":start"), startDate);
    query.bindValue(QStringLiteral(":end"), endDate);
    if (!query.exec()) return result;
    while (query.next()) result.append(QVariantMap {{QStringLiteral("category"), query.value(0)}, {QStringLiteral("subcategory"), query.value(1)}, {QStringLiteral("amount"), query.value(2)}});
    return result;
}

QVariantList FinanceStore::payeeMonthlyReport(int payeeId, const QString &startDate, const QString &endDate) const
{
    QVariantList result;
    if (!connected() || payeeId <= 0) return result;
    QSqlQuery query(m_database);
    query.prepare(QStringLiteral("SELECT strftime('%Y-%m', [when]) AS month, "
                                 "SUM(CASE WHEN multiplicand > 0 THEN amount ELSE 0 END) AS income, "
                                 "SUM(CASE WHEN multiplicand < 0 THEN amount ELSE 0 END) AS expenses, "
                                 "SUM(amount * multiplicand) AS balance FROM [Transaction] "
                                 "WHERE payee_id=:payee AND date([when]) BETWEEN date(:start) AND date(:end) "
                                 "GROUP BY strftime('%Y-%m', [when]) ORDER BY month"));
    query.bindValue(QStringLiteral(":payee"), payeeId);
    query.bindValue(QStringLiteral(":start"), startDate);
    query.bindValue(QStringLiteral(":end"), endDate);
    if (!query.exec()) return result;
    while (query.next()) result.append(QVariantMap {{QStringLiteral("month"), query.value(0)}, {QStringLiteral("income"), query.value(1)}, {QStringLiteral("expenses"), query.value(2)}, {QStringLiteral("balance"), query.value(3)}});
    return result;
}

QVariantList FinanceStore::payeeTransactionReport(int payeeId, const QString &startDate, const QString &endDate) const
{
    QVariantList result;
    if (!connected() || payeeId <= 0) return result;
    QSqlQuery query(m_database);
    query.prepare(QStringLiteral("SELECT t.[when], c.name AS category, s.name AS subcategory, t.amount*t.multiplicand AS amount, t.note "
                                 "FROM [Transaction] t LEFT JOIN Subcategory s ON s.subcategory_id=t.category_id "
                                 "LEFT JOIN Category c ON c.category_id=s.category_id "
                                 "WHERE t.payee_id=:payee AND date(t.[when]) BETWEEN date(:start) AND date(:end) "
                                 "ORDER BY date(t.[when]) DESC, t.transaction_id DESC"));
    query.bindValue(QStringLiteral(":payee"), payeeId);
    query.bindValue(QStringLiteral(":start"), startDate);
    query.bindValue(QStringLiteral(":end"), endDate);
    if (!query.exec()) return result;
    while (query.next()) result.append(QVariantMap {
        {QStringLiteral("date"), query.value(QStringLiteral("when"))},
        {QStringLiteral("category"), query.value(QStringLiteral("category"))},
        {QStringLiteral("subcategory"), query.value(QStringLiteral("subcategory"))},
        {QStringLiteral("amount"), query.value(QStringLiteral("amount"))},
        {QStringLiteral("note"), query.value(QStringLiteral("note"))}
    });
    return result;
}

QVariantMap FinanceStore::budget(const QString &month) const
{
    QVariantMap result {{QStringLiteral("income"), 0.0}, {QStringLiteral("items"), QVariantList()}};
    if (!connected()) return result;
    const QDate period = QDate::fromString(month + QStringLiteral("-01"), Qt::ISODate);
    if (!period.isValid()) return result;
    QSqlQuery plan(m_database);
    plan.prepare(QStringLiteral("SELECT home_budget_calculation_id, declared_income FROM Home_budget_calculation WHERE period BETWEEN :start AND :end ORDER BY period DESC LIMIT 1"));
    plan.bindValue(QStringLiteral(":start"), period.toString(Qt::ISODate));
    plan.bindValue(QStringLiteral(":end"), period.addMonths(1).addDays(-1).toString(Qt::ISODate));
    if (!plan.exec() || !plan.next()) return result;
    const int id = plan.value(0).toInt();
    result[QStringLiteral("income")] = plan.value(1).toDouble();
    QVariantList items;
    QSqlQuery fixed(m_database);
    fixed.prepare(QStringLiteral("SELECT fe.category_id, c.name, fe.amount FROM Fixed_expense fe JOIN Category c ON c.category_id=fe.category_id WHERE fe.home_budget_calculation=:id ORDER BY c.name"));
    fixed.bindValue(QStringLiteral(":id"), id);
    if (fixed.exec()) while (fixed.next()) items.append(QVariantMap {{QStringLiteral("categoryId"), fixed.value(0)}, {QStringLiteral("name"), fixed.value(1)}, {QStringLiteral("amount"), fixed.value(2).toDouble()}, {QStringLiteral("oneOff"), false}});
    QSqlQuery oneOff(m_database);
    oneOff.prepare(QStringLiteral("SELECT name, amount FROM One_off_expense WHERE home_budget_id=:id ORDER BY one_of_expense_id"));
    oneOff.bindValue(QStringLiteral(":id"), id);
    if (oneOff.exec()) while (oneOff.next()) items.append(QVariantMap {{QStringLiteral("categoryId"), 0}, {QStringLiteral("name"), oneOff.value(0)}, {QStringLiteral("amount"), oneOff.value(1).toDouble()}, {QStringLiteral("oneOff"), true}});
    result[QStringLiteral("items")] = items;
    return result;
}

QString FinanceStore::saveBudget(const QString &month, double income, const QVariantList &items)
{
    if (!connected()) return QStringLiteral("Baza GLMoney nie jest dostępna.");
    const QDate period = QDate::fromString(month + QStringLiteral("-01"), Qt::ISODate);
    if (!period.isValid() || income < 0) return QStringLiteral("Podaj prawidłowy miesiąc i dochód.");
    if (!m_database.transaction()) return m_database.lastError().text();
    int id = 0;
    QSqlQuery lookup(m_database);
    lookup.prepare(QStringLiteral("SELECT home_budget_calculation_id FROM Home_budget_calculation WHERE period BETWEEN :start AND :end ORDER BY period DESC LIMIT 1"));
    lookup.bindValue(QStringLiteral(":start"), period.toString(Qt::ISODate));
    lookup.bindValue(QStringLiteral(":end"), period.addMonths(1).addDays(-1).toString(Qt::ISODate));
    if (!lookup.exec()) { m_database.rollback(); return lookup.lastError().text(); }
    if (lookup.next()) id = lookup.value(0).toInt();
    QSqlQuery plan(m_database);
    if (id) {
        plan.prepare(QStringLiteral("UPDATE Home_budget_calculation SET period=:period, declared_income=:income WHERE home_budget_calculation_id=:id"));
        plan.bindValue(QStringLiteral(":id"), id);
    } else {
        plan.prepare(QStringLiteral("INSERT INTO Home_budget_calculation(period,declared_income) VALUES(:period,:income)"));
    }
    plan.bindValue(QStringLiteral(":period"), period.toString(Qt::ISODate));
    plan.bindValue(QStringLiteral(":income"), income);
    if (!plan.exec()) { m_database.rollback(); return plan.lastError().text(); }
    if (!id) id = plan.lastInsertId().toInt();
    QSqlQuery clearFixed(m_database);
    clearFixed.prepare(QStringLiteral("DELETE FROM Fixed_expense WHERE home_budget_calculation=:id"));
    clearFixed.bindValue(QStringLiteral(":id"), id);
    QSqlQuery clearOneOff(m_database);
    clearOneOff.prepare(QStringLiteral("DELETE FROM One_off_expense WHERE home_budget_id=:id"));
    clearOneOff.bindValue(QStringLiteral(":id"), id);
    if (!clearFixed.exec() || !clearOneOff.exec()) { const QString error = m_database.lastError().text(); m_database.rollback(); return error; }
    for (const QVariant &entry : items) {
        const QVariantMap item = entry.toMap();
        if (item.value(QStringLiteral("amount")).toDouble() < 0) { m_database.rollback(); return QStringLiteral("Kwoty nie mogą być ujemne."); }
        QSqlQuery insert(m_database);
        if (item.value(QStringLiteral("oneOff")).toBool()) {
            insert.prepare(QStringLiteral("INSERT INTO One_off_expense(name,amount,home_budget_id) VALUES(:name,:amount,:id)"));
            insert.bindValue(QStringLiteral(":name"), item.value(QStringLiteral("name")));
        } else {
            insert.prepare(QStringLiteral("INSERT INTO Fixed_expense(category_id,amount,home_budget_calculation) VALUES(:category,:amount,:id)"));
            insert.bindValue(QStringLiteral(":category"), item.value(QStringLiteral("categoryId")));
        }
        insert.bindValue(QStringLiteral(":amount"), item.value(QStringLiteral("amount")));
        insert.bindValue(QStringLiteral(":id"), id);
        if (!insert.exec()) { const QString error = insert.lastError().text(); m_database.rollback(); return error; }
    }
    if (!m_database.commit()) { const QString error = m_database.lastError().text(); m_database.rollback(); return error; }
    return QString();
}

QString FinanceStore::addTransaction(const QString &date, int payeeId, double amount,
                                     int subcategoryId, int memberId, int accountId,
                                     const QString &note, bool income)
{
    if (!connected()) return QStringLiteral("Baza GLMoney nie jest dostępna.");
    if (!QDate::fromString(date, Qt::ISODate).isValid() || amount <= 0 || accountId <= 0 || payeeId <= 0 || subcategoryId <= 0 || memberId <= 0)
        return QStringLiteral("Uzupełnij datę, konto, kontrahenta, kategorię, centrum kosztów i kwotę.");
    QSqlQuery query(m_database);
    query.prepare(QStringLiteral("INSERT INTO [Transaction] ([when], payee_id, amount, category_id, member_id, note, acount_id, multiplicand) "
                                 "VALUES (:date,:payee,:amount,:category,:member,:note,:account,:direction)"));
    query.bindValue(QStringLiteral(":date"), date);
    query.bindValue(QStringLiteral(":payee"), payeeId);
    query.bindValue(QStringLiteral(":amount"), amount);
    query.bindValue(QStringLiteral(":category"), subcategoryId);
    query.bindValue(QStringLiteral(":member"), memberId);
    query.bindValue(QStringLiteral(":note"), note);
    query.bindValue(QStringLiteral(":account"), accountId);
    query.bindValue(QStringLiteral(":direction"), income ? 1 : -1);
    if (!query.exec()) return query.lastError().text();
    emit transactionsChanged();
    return QString();
}

QVariantMap FinanceStore::previewCsv(const QString &path) const
{
    QVariantMap result;
    if (!connected()) { result.insert(QStringLiteral("error"), QStringLiteral("Baza GLMoney nie jest dostępna.")); return result; }
    const QUrl pathUrl = QUrl::fromUserInput(path);
    const QString localPath = pathUrl.isLocalFile() ? pathUrl.toLocalFile() : path;
    QFile file(localPath);
    if (!file.open(QIODevice::ReadOnly | QIODevice::Text)) { result.insert(QStringLiteral("error"), file.errorString()); return result; }
    QTextStream stream(&file);
    stream.setEncoding(QStringConverter::Utf8);
    QVariantList rows;
    int lineNumber = 0;
    const QLocale polish(QLocale::Polish);
    while (!stream.atEnd()) {
        const QString line = stream.readLine().trimmed();
        ++lineNumber;
        if (line.isEmpty()) continue;
        const QStringList columns = line.split(';');
        // Keep the same import contract as GLMoney: exactly seven fields,
        // date in field 1, description in field 2 and PLN amount in field 5.
        if (columns.size() != 7) continue;
        const QDate date = QDate::fromString(columns.at(0).trimmed().remove(QLatin1Char('"')), QStringLiteral("yyyy-MM-dd"));
        if (!date.isValid()) continue;
        QString amountText = columns.at(4).trimmed();
        amountText.remove(QStringLiteral("PLN"), Qt::CaseInsensitive);
        amountText.remove(QLatin1Char(' '));
        amountText.remove(QLatin1Char('"'));
        bool ok = false;
        const double signedAmount = polish.toDouble(amountText.trimmed(), &ok);
        if (!ok) { result.insert(QStringLiteral("error"), QStringLiteral("Nieprawidłowa kwota w wierszu %1.").arg(lineNumber)); return result; }
        rows.append(QVariantMap {
            {QStringLiteral("date"), date.toString(Qt::ISODate)},
            {QStringLiteral("description"), columns.at(1).trimmed().remove(QLatin1Char('"'))},
            {QStringLiteral("amount"), signedAmount},
            {QStringLiteral("include"), true}
        });
    }
    if (rows.isEmpty()) result.insert(QStringLiteral("error"), QStringLiteral("Plik nie zawiera transakcji w formacie GLMoney (7 pól rozdzielonych średnikami)."));
    result.insert(QStringLiteral("rows"), rows);
    return result;
}

QString FinanceStore::importCsvRows(int accountId, const QVariantList &rows)
{
    if (!connected()) return QStringLiteral("Baza GLMoney nie jest dostępna.");
    if (accountId <= 0) return QStringLiteral("Wybierz konto dla importowanych transakcji.");
    int selected = 0;
    for (const QVariant &rowValue : rows) {
        const QVariantMap row = rowValue.toMap();
        if (!row.value(QStringLiteral("include")).toBool()) continue;
        ++selected;
        if (!QDate::fromString(row.value(QStringLiteral("date")).toString(), Qt::ISODate).isValid()
            || row.value(QStringLiteral("payeeId")).toInt() <= 0
            || row.value(QStringLiteral("memberId")).toInt() <= 0
            || row.value(QStringLiteral("subcategoryId")).toInt() <= 0
            || !row.value(QStringLiteral("amount")).isValid())
            return QStringLiteral("Uzupełnij kontrahenta, centrum kosztów i podkategorię w każdym zaznaczonym wierszu.");
        QSqlQuery payeeCheck(m_database);
        payeeCheck.prepare(QStringLiteral("SELECT is_visible FROM Payee WHERE payee_id=:id"));
        payeeCheck.bindValue(QStringLiteral(":id"), row.value(QStringLiteral("payeeId")));
        if (!payeeCheck.exec() || !payeeCheck.next() || !payeeCheck.value(0).toBool())
            return QStringLiteral("Każda zaznaczona transakcja musi mieć widocznego kontrahenta.");
    }
    if (!selected) return QStringLiteral("Zaznacz co najmniej jedną transakcję do importu.");
    if (!m_database.transaction()) return m_database.lastError().text();
    int imported = 0;
    for (const QVariant &rowValue : rows) {
        const QVariantMap row = rowValue.toMap();
        if (!row.value(QStringLiteral("include")).toBool()) continue;
        const double signedAmount = row.value(QStringLiteral("amount")).toDouble();
        QSqlQuery insert(m_database);
        insert.prepare(QStringLiteral("INSERT INTO [Transaction] ([when],payee_id,amount,category_id,member_id,note,acount_id,multiplicand) VALUES (:date,:payee,:amount,:category,:member,:note,:account,:direction)"));
        insert.bindValue(QStringLiteral(":date"), row.value(QStringLiteral("date")));
        insert.bindValue(QStringLiteral(":payee"), row.value(QStringLiteral("payeeId")));
        insert.bindValue(QStringLiteral(":amount"), qAbs(signedAmount));
        insert.bindValue(QStringLiteral(":category"), row.value(QStringLiteral("subcategoryId")));
        insert.bindValue(QStringLiteral(":member"), row.value(QStringLiteral("memberId")));
        insert.bindValue(QStringLiteral(":note"), row.value(QStringLiteral("note")).toString().trimmed());
        insert.bindValue(QStringLiteral(":account"), accountId);
        insert.bindValue(QStringLiteral(":direction"), signedAmount > 0 ? 1 : -1);
        if (!insert.exec()) { const QString error = insert.lastError().text(); m_database.rollback(); return QStringLiteral("Import przerwany: %1").arg(error); }
        ++imported;
    }
    if (!m_database.commit()) { const QString error = m_database.lastError().text(); m_database.rollback(); return error; }
    emit transactionsChanged();
    return QStringLiteral("Zaimportowano %1 transakcji.").arg(imported);
}

QString FinanceStore::importCsv(const QString &path, int accountId, int payeeId, int subcategoryId, int memberId)
{
    if (!connected()) return QStringLiteral("Baza GLMoney nie jest dostępna.");
    if (accountId <= 0 || payeeId <= 0 || subcategoryId <= 0 || memberId <= 0) return QStringLiteral("Wybierz konto, kontrahenta, podkategorię i centrum kosztów.");
    const QUrl pathUrl = QUrl::fromUserInput(path);
    const QString localPath = pathUrl.isLocalFile() ? pathUrl.toLocalFile() : path;
    QFile file(localPath);
    if (!file.open(QIODevice::ReadOnly | QIODevice::Text)) return file.errorString();
    QTextStream stream(&file);
    stream.setEncoding(QStringConverter::Utf8);
    if (!m_database.transaction()) return m_database.lastError().text();
    int imported = 0;
    int lineNumber = 0;
    while (!stream.atEnd()) {
        const QString line = stream.readLine().trimmed();
        ++lineNumber;
        if (line.isEmpty()) continue;
        const QStringList columns = line.split(';');
        // GLMoney's import dialog accepts exactly seven semicolon-delimited
        // fields. It reads date from field 1, description from field 2 and
        // signed PLN amount from field 5; other fields are intentionally not
        // mapped into the transaction.
        if (columns.size() != 7) continue;
        const QDate date = QDate::fromString(columns.at(0).trimmed().remove(QLatin1Char('"')), QStringLiteral("yyyy-MM-dd"));
        if (!date.isValid()) continue;
        QString amountText = columns.at(4).trimmed();
        amountText.remove(QStringLiteral("PLN"), Qt::CaseInsensitive);
        amountText.remove(QLatin1Char(' '));
        amountText.remove(QLatin1Char('"'));
        const QLocale polish(QLocale::Polish);
        bool ok = false;
        const double signedAmount = polish.toDouble(amountText.trimmed(), &ok);
        if (!ok) { m_database.rollback(); return QStringLiteral("Nieprawidłowa kwota w wierszu %1.").arg(lineNumber); }
        QSqlQuery insert(m_database);
        insert.prepare(QStringLiteral("INSERT INTO [Transaction] ([when],payee_id,amount,category_id,member_id,note,acount_id,multiplicand) VALUES (:date,:payee,:amount,:category,:member,:note,:account,:direction)"));
        insert.bindValue(QStringLiteral(":date"), date.toString(Qt::ISODate));
        insert.bindValue(QStringLiteral(":payee"), payeeId);
        insert.bindValue(QStringLiteral(":amount"), qAbs(signedAmount));
        insert.bindValue(QStringLiteral(":category"), subcategoryId);
        insert.bindValue(QStringLiteral(":member"), memberId);
        // GLMoney shows the imported description as a preview/progress label;
        // it does not save that field as the transaction note.
        insert.bindValue(QStringLiteral(":note"), QString());
        insert.bindValue(QStringLiteral(":account"), accountId);
        insert.bindValue(QStringLiteral(":direction"), signedAmount > 0 ? 1 : -1);
        if (!insert.exec()) { const QString error = insert.lastError().text(); m_database.rollback(); return QStringLiteral("Wiersz %1: %2").arg(lineNumber).arg(error); }
        ++imported;
    }
    if (!imported) { m_database.rollback(); return QStringLiteral("Plik nie zawiera transakcji."); }
    if (!m_database.commit()) { const QString error = m_database.lastError().text(); m_database.rollback(); return error; }
    emit transactionsChanged();
    return QStringLiteral("Zaimportowano %1 transakcji.").arg(imported);
}

QString FinanceStore::exportCsv(const QString &path, const QString &startDate, const QString &endDate, int accountId) const
{
    if (!connected()) return QStringLiteral("Baza GLMoney nie jest dostępna.");
    const QUrl pathUrl = QUrl::fromUserInput(path);
    const QString localPath = pathUrl.isLocalFile() ? pathUrl.toLocalFile() : path;
    QFile file(localPath);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Text | QIODevice::Truncate)) return file.errorString();
    QTextStream stream(&file);
    stream.setEncoding(QStringConverter::Utf8);
    QSqlQuery query(m_database);
    query.prepare(QStringLiteral("SELECT a.name,p.name,m.name,t.[when],t.amount*t.multiplicand,c.name,s.name,t.note "
                                 "FROM [Transaction] t LEFT JOIN Account a ON a.account_id=t.acount_id "
                                 "LEFT JOIN Payee p ON p.payee_id=t.payee_id LEFT JOIN Member m ON m.member_id=t.member_id "
                                 "LEFT JOIN Subcategory s ON s.subcategory_id=t.category_id LEFT JOIN Category c ON c.category_id=s.category_id "
                                 "WHERE date(t.[when]) BETWEEN date(:start) AND date(:end) AND (:account=0 OR t.acount_id=:account) ORDER BY t.[when],t.transaction_id"));
    query.bindValue(QStringLiteral(":start"), startDate);
    query.bindValue(QStringLiteral(":end"), endDate);
    query.bindValue(QStringLiteral(":account"), accountId);
    if (!query.exec()) return query.lastError().text();
    auto csv = [](QString value) { value.replace(QStringLiteral("\""), QStringLiteral("\"\"")); return QStringLiteral("\"") + value + QStringLiteral("\""); };
    while (query.next()) {
        QStringList columns;
        for (int i = 0; i < 7; ++i) columns << csv(query.value(i).toString());
        columns << csv(query.value(7).toString());
        stream << columns.join(QLatin1Char(';')) << Qt::endl;
    }
    file.close();
    return QString();
}

QString FinanceStore::transfer(int sourceAccount, int sourcePayee, int sourceSubcategory,
                               int targetAccount, int targetPayee, int targetSubcategory,
                               int memberId, const QString &date, double amount)
{
    if (!connected()) return QStringLiteral("Baza GLMoney nie jest dostępna.");
    if (sourceAccount <= 0 || targetAccount <= 0 || sourceAccount == targetAccount || sourcePayee <= 0 || targetPayee <= 0 || sourceSubcategory <= 0 || targetSubcategory <= 0 || memberId <= 0 || amount <= 0 || !QDate::fromString(date, Qt::ISODate).isValid())
        return QStringLiteral("Uzupełnij oba konta, płatników lustrzanych, kategorie, centrum kosztów, datę i kwotę. Konta źródłowe i docelowe muszą być różne.");
    if (!m_database.transaction()) return m_database.lastError().text();
    QSqlQuery query(m_database);
    query.prepare(QStringLiteral("INSERT INTO [Transaction] ([when],payee_id,amount,category_id,member_id,note,acount_id,multiplicand) "
                                 "VALUES (:date,:payee,:amount,:category,:member,:note,:account,:direction)"));
    auto insert = [&](int account, int payee, int category, int direction) {
        query.bindValue(QStringLiteral(":date"), date);
        query.bindValue(QStringLiteral(":payee"), payee);
        query.bindValue(QStringLiteral(":amount"), amount);
        query.bindValue(QStringLiteral(":category"), category);
        query.bindValue(QStringLiteral(":member"), memberId);
        query.bindValue(QStringLiteral(":note"), QStringLiteral("Transfer środków pomiędzy kontami"));
        query.bindValue(QStringLiteral(":account"), account);
        query.bindValue(QStringLiteral(":direction"), direction);
        return query.exec();
    };
    if (!insert(sourceAccount, targetPayee, targetSubcategory, -1) || !insert(targetAccount, sourcePayee, sourceSubcategory, 1)) {
        const QString error = query.lastError().text();
        m_database.rollback();
        return error;
    }
    if (!m_database.commit()) { const QString error = m_database.lastError().text(); m_database.rollback(); return error; }
    emit transactionsChanged();
    return QString();
}

QString FinanceStore::addDictionaryEntry(const QString &kind, const QString &name, const QString &description, int parentId)
{
    if (!connected()) return QStringLiteral("Baza GLMoney nie jest dostępna.");
    const QString trimmed = name.trimmed();
    if (trimmed.isEmpty()) return QStringLiteral("Podaj nazwę.");
    QString sql;
    if (kind == QStringLiteral("accounts")) sql = QStringLiteral("INSERT INTO Account(name,description) VALUES(:name,:description)");
    else if (kind == QStringLiteral("members")) sql = QStringLiteral("INSERT INTO Member(name) VALUES(:name)");
    else if (kind == QStringLiteral("payees")) sql = QStringLiteral("INSERT INTO Payee(name,description,subcategory_id) VALUES(:name,:description,:parent)");
    else if (kind == QStringLiteral("categories")) sql = QStringLiteral("INSERT INTO Category(name) VALUES(:name)");
    else if (kind == QStringLiteral("subcategories")) sql = QStringLiteral("INSERT INTO Subcategory(name,category_id) VALUES(:name,:parent)");
    else return QStringLiteral("Nieznany typ słownika.");
    QSqlQuery query(m_database);
    query.prepare(sql);
    query.bindValue(QStringLiteral(":name"), trimmed);
    query.bindValue(QStringLiteral(":description"), description.trimmed());
    query.bindValue(QStringLiteral(":parent"), parentId);
    if (!query.exec()) return query.lastError().text();
    emit dictionariesChanged();
    return QString();
}
