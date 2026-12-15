#pragma once

#include <QByteArray>
#include <QList>
#include <QMap>
#include <QSslCertificate>
#include <QString>
#include <QStringList>

// Trust on first use for 802.1X (PEAP, TTLS) networks.
//
// The server certificate chain comes from wpa_supplicant's Certification
// signals during a probe connection. wpa_supplicant (OpenSSL) accepts only a
// self-signed root as the CA certificate of a profile: an intermediate or the
// server certificate itself fails. So the pin is the root that the server
// sends, or the system root that issued the top certificate of the chain.
// The server names of the leaf certificate go to 802-1x.domain-match.
namespace EnterpriseTrust {

struct Decision {
    bool pinnable = false;
    QByteArray rootDer;        // DER of the root to pin (802-1x.ca-cert blob)
    QString rootSource;        // "server" or "system", empty when not pinnable
    QString rootName;          // root CA subject for the review card
    QString rootFingerprint;   // SHA-256 of the root, AA:BB:..
    QString issuer;            // issuer of the server certificate
    QStringList serverNames;   // dNSName entries of the leaf, else its CN
    QString reason;            // why the chain cannot be pinned
};

// chain: certificate DER by depth, 0 = server certificate
Decision evaluate(const QMap<int, QByteArray> &chain, const QList<QSslCertificate> &systemRoots);

QString fingerprint(const QSslCertificate &certificate);

} // namespace EnterpriseTrust
