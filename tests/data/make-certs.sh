#!/bin/bash
# Makes the certificates for tests/enterprise_trust_test.cpp. Run it in this
# folder only to replace them; the tests compare against the files.
set -euo pipefail
cd "$(dirname "$0")"
days=36500
ec=(-newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes)
ext_ca=$(mktemp); ext_int=$(mktemp); ext_srv=$(mktemp); ext_cn=$(mktemp)
trap 'rm -f "$ext_ca" "$ext_int" "$ext_srv" "$ext_cn" ./*.key ./*.csr ./*.srl' EXIT
printf "basicConstraints=critical,CA:true\nkeyUsage=critical,keyCertSign,cRLSign\n" > "$ext_ca"
printf "basicConstraints=critical,CA:true,pathlen:0\nkeyUsage=critical,keyCertSign,cRLSign\nsubjectKeyIdentifier=hash\nauthorityKeyIdentifier=keyid\n" > "$ext_int"
printf "basicConstraints=CA:false\nextendedKeyUsage=serverAuth\nauthorityKeyIdentifier=keyid\nsubjectAltName=DNS:radius.chill.test,DNS:radius2.chill.test\n" > "$ext_srv"
printf "basicConstraints=CA:false\nextendedKeyUsage=serverAuth\n" > "$ext_cn"

# root CA, and an expired root with the same name and another key
openssl req -x509 "${ec[@]}" -keyout root.key -out root.pem -days $days -subj "/O=Chill Test/CN=Chill Test Root CA" -extensions v3_ca -addext basicConstraints=critical,CA:true -addext keyUsage=critical,keyCertSign,cRLSign
openssl req -x509 "${ec[@]}" -keyout old-root.key -out old-root.pem -not_before 20200101000000Z -not_after 20210101000000Z -subj "/O=Chill Test/CN=Chill Test Root CA" -addext basicConstraints=critical,CA:true -addext keyUsage=critical,keyCertSign,cRLSign
# intermediate
openssl req "${ec[@]}" -keyout int.key -out int.csr -subj "/O=Chill Test/CN=Chill Test Intermediate CA"
openssl x509 -req -in int.csr -CA root.pem -CAkey root.key -CAcreateserial -out int.pem -days $days -extfile "$ext_int"
# server with two dNSName entries
openssl req "${ec[@]}" -keyout server.key -out server.csr -subj "/O=Chill Test/CN=radius.chill.test"
openssl x509 -req -in server.csr -CA int.pem -CAkey int.key -CAcreateserial -out server.pem -days $days -extfile "$ext_srv"
# server with a CN and no dNSName
openssl req "${ec[@]}" -keyout server-cn.key -out server-cn.csr -subj "/O=Chill Test/CN=nps.chill.test"
openssl x509 -req -in server-cn.csr -CA int.pem -CAkey int.key -CAcreateserial -out server-cn.pem -days $days -extfile "$ext_cn"
# server with no name at all
openssl req "${ec[@]}" -keyout server-noname.key -out server-noname.csr -subj "/O=Chill Test"
openssl x509 -req -in server-noname.csr -CA int.pem -CAkey int.key -CAcreateserial -out server-noname.pem -days $days -extfile "$ext_cn"

openssl x509 -in root.pem -noout -fingerprint -sha256 | cut -d= -f2 > root.sha256
