#include "FinanceStore.h"

#include <QDate>
#include <QLocale>
#include <QSqlError>
#include <QSqlQuery>
#include <QVariantMap>
#include <QUuid>

FinanceStore::FinanceStore(QObject *parent) : QObject(parent),
    m_connectionName(QStringLiteral("glmoney-modern-%1").arg(QUuid::createUuid().toString(QUuid::WithoutBraces)))
{
    m_database = QSqlDatabase::addDatabase(QStringLiteral("QSQLITE"), m_connectionName);
    m_database.setDatabaseName(QStringLiteral("./data_budzet.db"));
    if (!m_database.open())
        qWarning() << "GLMoney database unavailable:" << m_database.lastError().text();
}

FinanceStore::~FinanceStore()
{
    m_database.close();
    m_database = QSqlDatabase();
    QSqlDatabase::removeDatabase(m_connectionName);
}

bool FinanceStore::connected() const { return m_database.isOpen(); }
QString FinanceStore::status() const
{
    return connected() ? QStringLiteral("Połączono z data_budzet.db")
                       : QStringLiteral("Tryb demonstracyjny · nie znaleziono ./data_budzet.db");
}

QVariantList FinanceStore::recentTransactions(int limit) const
{
    QVariantList result;
    if (!connected()) return result;

    QSqlQuery query(m_database);
    query.prepare(QStringLiteral(
        "SELECT t.transaction_id, t.[when], p.name, t.amount, t.note, a.name, t.multiplicand "
        "FROM [Transaction] t "
        "LEFT JOIN Payee p ON p.payee_id = t.payee_id "
        "LEFT JOIN Account a ON a.account_id = t.acount_id "
        "ORDER BY t.[when] DESC, t.transaction_id DESC LIMIT :limit"));
    query.bindValue(QStringLiteral(":limit"), qBound(1, limit, 100));
    if (!query.exec()) {
        qWarning() << "Unable to read GLMoney transactions:" << query.lastError().text();
        return result;
    }

    while (query.next()) {
        const bool income = query.value(6).toInt() > 0;
        const QString name = query.value(2).toString().isEmpty()
            ? QStringLiteral("Transakcja") : query.value(2).toString();
        const double amount = query.value(3).toDouble();
        const QDate date = QDate::fromString(query.value(1).toString().left(10), Qt::ISODate);
        QVariantMap item;
        item.insert(QStringLiteral("name"), name);
        item.insert(QStringLiteral("detail"), query.value(5).toString());
        item.insert(QStringLiteral("date"), date.isValid() ? QLocale(QLocale::Polish).toString(date, QStringLiteral("d MMM")) : query.value(1).toString());
        item.insert(QStringLiteral("amount"), QStringLiteral("%1 %2 zł").arg(income ? QStringLiteral("+") : QStringLiteral("−"), QLocale(QLocale::Polish).toString(amount, 'f', 2)));
        item.insert(QStringLiteral("income"), income);
        item.insert(QStringLiteral("icon"), income ? QStringLiteral("↗") : QStringLiteral("−"));
        item.insert(QStringLiteral("tint"), income ? QStringLiteral("#e8f7ef") : QStringLiteral("#fff1e8"));
        item.insert(QStringLiteral("color"), income ? QStringLiteral("#209365") : QStringLiteral("#dc8251"));
        result.append(item);
    }
    return result;
}

QString FinanceStore::addTransaction(const QString &description, double amount, bool income)
{
    if (!connected()) {
        return QStringLiteral("Baza GLMoney nie jest dostępna.");
    }
    QSqlQuery accountQuery(m_database);
    if (!accountQuery.exec(QStringLiteral("SELECT account_id FROM Account ORDER BY account_id LIMIT 1")) || !accountQuery.next()) {
        return QStringLiteral("Dodaj konto w GLMoney przed zapisaniem transakcji.");
    }
    QSqlQuery payeeQuery(m_database);
    payeeQuery.prepare(QStringLiteral("SELECT payee_id FROM Payee WHERE name = :name LIMIT 1"));
    payeeQuery.bindValue(QStringLiteral(":name"), description.trimmed());
    if (!payeeQuery.exec()) {
        return payeeQuery.lastError().text();
    }
    QVariant payeeId;
    if (payeeQuery.next()) payeeId = payeeQuery.value(0);

    QSqlQuery insert(m_database);
    insert.prepare(QStringLiteral("INSERT INTO [Transaction] ([when], payee_id, amount, note, acount_id, multiplicand) "
                                  "VALUES (:date, :payee, :amount, :note, :account, :direction)"));
    insert.bindValue(QStringLiteral(":date"), QDate::currentDate().toString(Qt::ISODate));
    insert.bindValue(QStringLiteral(":payee"), payeeId);
    insert.bindValue(QStringLiteral(":amount"), amount);
    insert.bindValue(QStringLiteral(":note"), payeeId.isValid() ? QString() : description.trimmed());
    insert.bindValue(QStringLiteral(":account"), accountQuery.value(0));
    insert.bindValue(QStringLiteral(":direction"), income ? 1 : -1);
    if (!insert.exec()) {
        return insert.lastError().text();
    }
    emit transactionsChanged();
    return QString();
}
