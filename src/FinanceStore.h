#pragma once

#include <QObject>
#include <QSqlDatabase>
#include <QVariantList>

class FinanceStore final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool connected READ connected NOTIFY connectedChanged)
    Q_PROPERTY(QString status READ status NOTIFY connectedChanged)
    Q_PROPERTY(QString databasePath READ databasePath NOTIFY connectedChanged)

public:
    explicit FinanceStore(QObject *parent = nullptr);
    ~FinanceStore() override;

    bool connected() const;
    QString status() const;
    QString databasePath() const;
    Q_INVOKABLE bool connectDatabase(const QString &path);
    Q_INVOKABLE QVariantList dictionary(const QString &kind, int parentId = 0) const;
    Q_INVOKABLE QVariantMap payeeDetails(int payeeId) const;
    Q_INVOKABLE QString updatePayeeSuggestion(int payeeId, int subcategoryId, bool visible);
    Q_INVOKABLE QVariantList transactions(const QString &startDate, const QString &endDate, int accountId = 0) const;
    Q_INVOKABLE QVariantMap monthlySummary(int year, int month) const;
    Q_INVOKABLE QVariantList expenseBreakdown(const QString &startDate, const QString &endDate) const;
    Q_INVOKABLE QVariantList payeeMonthlyReport(int payeeId, const QString &startDate, const QString &endDate) const;
    Q_INVOKABLE QVariantList payeeTransactionReport(int payeeId, const QString &startDate, const QString &endDate) const;
    Q_INVOKABLE QVariantMap budget(const QString &month) const;
    Q_INVOKABLE QString saveBudget(const QString &month, double income, const QVariantList &items);
    Q_INVOKABLE QString addTransaction(const QString &date, int payeeId, double amount,
                                       int subcategoryId, int memberId, int accountId,
                                       const QString &note, bool income);
    Q_INVOKABLE QString importCsv(const QString &path, int accountId, int payeeId, int subcategoryId, int memberId);
    Q_INVOKABLE QVariantMap previewCsv(const QString &path) const;
    Q_INVOKABLE QString importCsvRows(int accountId, const QVariantList &rows);
    Q_INVOKABLE QString exportCsv(const QString &path, const QString &startDate, const QString &endDate, int accountId = 0) const;
    Q_INVOKABLE QString transfer(int sourceAccount, int sourcePayee, int sourceSubcategory,
                                 int targetAccount, int targetPayee, int targetSubcategory,
                                 int memberId, const QString &date, double amount);
    Q_INVOKABLE QString addDictionaryEntry(const QString &kind, const QString &name,
                                           const QString &description = QString(), int parentId = 0);

signals:
    void connectedChanged();
    void transactionsChanged();
    void dictionariesChanged();

private:
    QSqlDatabase m_database;
    QString m_connectionName;
    QString m_databasePath;
    QString m_status;
    bool m_schemaReady {false};
};
