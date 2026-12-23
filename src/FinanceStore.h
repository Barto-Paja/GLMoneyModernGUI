#pragma once

#include <QObject>
#include <QSqlDatabase>
#include <QVariantList>

class FinanceStore final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool connected READ connected NOTIFY connectedChanged)
    Q_PROPERTY(QString status READ status NOTIFY connectedChanged)

public:
    explicit FinanceStore(QObject *parent = nullptr);
    ~FinanceStore() override;

    bool connected() const;
    QString status() const;
    Q_INVOKABLE QVariantList recentTransactions(int limit = 8) const;
    Q_INVOKABLE QString addTransaction(const QString &description, double amount, bool income);

signals:
    void connectedChanged();
    void transactionsChanged();

private:
    QSqlDatabase m_database;
    QString m_connectionName;
};
