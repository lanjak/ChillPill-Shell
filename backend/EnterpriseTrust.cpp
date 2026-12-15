#include "EnterpriseTrust.h"

#include <QCryptographicHash>
#include <QDateTime>
#include <QSsl>
#include <QSslCertificateExtension>

namespace EnterpriseTrust {

namespace {

// hex digits only, lower case: Qt gives the subject key id as "AB:CD:.."
// and the authority key id as "abcd.."
QByteArray normalizedKeyId(const QVariant &value) {
    QByteArray id = value.toString().toLatin1().toLower();
    id.replace(':', QByteArray());
    return id;
}

QByteArray keyIdentifier(const QSslCertificate &certificate, bool authority) {
    const QString name = authority ? QStringLiteral("authorityKeyIdentifier") : QStringLiteral("subjectKeyIdentifier");
    for (const QSslCertificateExtension &extension : certificate.extensions()) {
        if (extension.name() != name)
            continue;
        return normalizedKeyId(authority ? extension.value().toMap().value(QStringLiteral("keyid")) : extension.value());
    }
    return {};
}

// the issuer DN of `child` is the subject DN of `parent`, and the key ids
// match when both certificates have one: a root with the same name and
// another key (a re-issued root) is not the issuer
bool issuedBy(const QSslCertificate &child, const QSslCertificate &parent) {
    const QByteArray authorityKeyId = keyIdentifier(child, true);
    const QByteArray subjectKeyId = keyIdentifier(parent, false);
    if (!authorityKeyId.isEmpty() && !subjectKeyId.isEmpty() && authorityKeyId != subjectKeyId)
        return false;

    const QList<QByteArray> issuerAttributes = child.issuerInfoAttributes();
    const QList<QByteArray> subjectAttributes = parent.subjectInfoAttributes();
    if (issuerAttributes.isEmpty() || issuerAttributes.size() != subjectAttributes.size())
        return false;
    for (const QByteArray &attribute : issuerAttributes) {
        if (child.issuerInfo(attribute) != parent.subjectInfo(attribute))
            return false;
    }
    return true;
}

QString firstOf(const QStringList &values) {
    return values.isEmpty() ? QString() : values.constFirst();
}

} // namespace

QString fingerprint(const QSslCertificate &certificate) {
    return QString::fromLatin1(certificate.digest(QCryptographicHash::Sha256).toHex(':').toUpper());
}

Decision evaluate(const QMap<int, QByteArray> &chain, const QList<QSslCertificate> &systemRoots) {
    Decision decision;

    if (!chain.contains(0)) {
        decision.reason = QStringLiteral("The server sent no certificate.");
        return decision;
    }

    const QSslCertificate leaf(chain.value(0), QSsl::Der);
    if (leaf.isNull()) {
        decision.reason = QStringLiteral("The server certificate cannot be read.");
        return decision;
    }

    decision.issuer = leaf.issuerDisplayName();
    decision.serverNames = leaf.subjectAlternativeNames().values(QSsl::DnsEntry);
    if (decision.serverNames.isEmpty()) {
        const QString commonName = firstOf(leaf.subjectInfo(QSslCertificate::CommonName));
        if (!commonName.isEmpty())
            decision.serverNames.append(commonName);
    }
    decision.serverNames.removeDuplicates();
    decision.serverNames.sort();
    if (decision.serverNames.isEmpty()) {
        decision.reason = QStringLiteral("The server certificate has no server name.");
        return decision;
    }

    // the server sends its chain leaf first; the highest depth is the top
    const QSslCertificate top(chain.last(), QSsl::Der);
    if (top.isNull()) {
        decision.reason = QStringLiteral("A certificate in the server chain cannot be read.");
        return decision;
    }

    QSslCertificate root;
    if (top.isSelfSigned()) {
        root = top;
        decision.rootSource = QStringLiteral("server");
    } else {
        // several system roots can share a name (a renewed root); the one
        // that is valid now and expires last is the one the server uses
        const QDateTime now = QDateTime::currentDateTimeUtc();
        for (const QSslCertificate &candidate : systemRoots) {
            if (!candidate.isSelfSigned() || !issuedBy(top, candidate))
                continue;
            const bool valid = candidate.effectiveDate() <= now && now <= candidate.expiryDate();
            const bool rootValid = !root.isNull() && root.effectiveDate() <= now && now <= root.expiryDate();
            if (root.isNull() || (valid && !rootValid) || (valid == rootValid && candidate.expiryDate() > root.expiryDate()))
                root = candidate;
        }
        if (!root.isNull())
            decision.rootSource = QStringLiteral("system");
    }

    if (root.isNull()) {
        decision.reason = QStringLiteral("The server does not send its root certificate, and this computer does not trust its issuer (%1).")
                              .arg(top.issuerDisplayName());
        return decision;
    }

    decision.pinnable = true;
    decision.rootDer = root.toDer();
    decision.rootName = root.subjectDisplayName();
    decision.rootFingerprint = fingerprint(root);
    return decision;
}

} // namespace EnterpriseTrust
