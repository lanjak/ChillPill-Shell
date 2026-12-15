// Unit tests for backend/EnterpriseTrust: which root ChillPill pins for an
// 802.1X network. Certificates: tests/data/make-certs.sh.
#include "EnterpriseTrust.h"

#include <QFile>
#include <QTest>

namespace {

QByteArray der(const char *name) {
    QFile file(QStringLiteral(TEST_DATA_DIR "/") + QLatin1String(name));
    if (!file.open(QIODevice::ReadOnly))
        qFatal("missing test certificate %s", name);
    return QSslCertificate(file.readAll(), QSsl::Pem).toDer();
}

QSslCertificate cert(const char *name) {
    return QSslCertificate(der(name), QSsl::Der);
}

QMap<int, QByteArray> chainOf(std::initializer_list<const char *> names) {
    QMap<int, QByteArray> chain;
    int depth = 0;
    for (const char *name : names)
        chain.insert(depth++, der(name));
    return chain;
}

} // namespace

class EnterpriseTrustTest : public QObject {
    Q_OBJECT

private slots:
    // most RADIUS servers send server + intermediate; the root is a system CA
    void pinsSystemRootWhenServerOmitsIt() {
        const auto decision = EnterpriseTrust::evaluate(chainOf({"server.pem", "int.pem"}), {cert("root.pem")});
        QVERIFY(decision.pinnable);
        QCOMPARE(decision.rootSource, QStringLiteral("system"));
        QCOMPARE(decision.rootDer, der("root.pem"));
        QCOMPARE(decision.serverNames, (QStringList {QStringLiteral("radius.chill.test"), QStringLiteral("radius2.chill.test")}));
        QCOMPARE(decision.issuer, QStringLiteral("Chill Test Intermediate CA"));
        QCOMPARE(decision.rootName, QStringLiteral("Chill Test Root CA"));
    }

    void pinsRootThatServerSends() {
        const auto decision = EnterpriseTrust::evaluate(chainOf({"server.pem", "int.pem", "root.pem"}), {});
        QVERIFY(decision.pinnable);
        QCOMPARE(decision.rootSource, QStringLiteral("server"));
        QCOMPARE(decision.rootDer, der("root.pem"));
    }

    // wpa_supplicant does not accept an intermediate as the CA certificate
    void refusesChainWithoutReachableRoot() {
        const auto decision = EnterpriseTrust::evaluate(chainOf({"server.pem", "int.pem"}), {cert("old-root.pem")});
        QVERIFY(!decision.pinnable);
        QVERIFY(decision.rootDer.isEmpty());
        QVERIFY(decision.reason.contains(QStringLiteral("Chill Test Root CA")));
    }

    void prefersValidRootOverExpiredRootWithSameName() {
        const auto decision = EnterpriseTrust::evaluate(chainOf({"server.pem", "int.pem"}), {cert("root.pem"), cert("old-root.pem")});
        QVERIFY(decision.pinnable);
        QCOMPARE(decision.rootDer, der("root.pem"));
        const auto reversed = EnterpriseTrust::evaluate(chainOf({"server.pem", "int.pem"}), {cert("old-root.pem"), cert("root.pem")});
        QCOMPARE(reversed.rootDer, der("root.pem"));
    }

    void usesCommonNameWhenNoDnsName() {
        const auto decision = EnterpriseTrust::evaluate(chainOf({"server-cn.pem", "int.pem", "root.pem"}), {});
        QVERIFY(decision.pinnable);
        QCOMPARE(decision.serverNames, QStringList {QStringLiteral("nps.chill.test")});
    }

    void refusesServerWithoutName() {
        const auto decision = EnterpriseTrust::evaluate(chainOf({"server-noname.pem", "int.pem", "root.pem"}), {});
        QVERIFY(!decision.pinnable);
        QVERIFY(!decision.reason.isEmpty());
    }

    void refusesEmptyChain() {
        QVERIFY(!EnterpriseTrust::evaluate({}, {cert("root.pem")}).pinnable);
    }

    void fingerprintMatchesOpenssl() {
        QFile file(QStringLiteral(TEST_DATA_DIR "/root.sha256"));
        QVERIFY(file.open(QIODevice::ReadOnly));
        QCOMPARE(EnterpriseTrust::fingerprint(cert("root.pem")), QString::fromLatin1(file.readAll().trimmed()));
    }
};

QTEST_GUILESS_MAIN(EnterpriseTrustTest)
#include "enterprise_trust_test.moc"
