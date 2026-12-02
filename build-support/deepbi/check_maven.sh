#!/usr/bin/env bash
set -euo pipefail

settings_file=$HOME/.m2/settings.xml
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
mkdir -p "$HOME/.m2"

url=https://repo.maven.apache.org/maven2/com/github/seahen/maven-s3-wagon/1.3.3/maven-s3-wagon-1.3.3.pom
# choose once per job without waiting for Maven's download retries
curl_status=0
http_code=$(curl --silent --show-error --location --connect-timeout 5 --max-time 20 \
  --output /dev/null --write-out '%{http_code}' "$url") || curl_status=$?
echo "Maven Central HTTP $http_code (curl exit $curl_status)"

repository=central
case "$curl_status" in
  0)
    case "$http_code" in
      200) ;;
      429|5??) repository=google-maven-central ;;
      *) echo "Central probe failed: HTTP $http_code" >&2; exit 1 ;;
    esac
    ;;
  5|6|7|18|28|52|55|56) repository=google-maven-central ;;
  *) exit "$curl_status" ;;
esac

if [[ $repository == central ]]; then
  printf '%s\n' '<settings xmlns="http://maven.apache.org/SETTINGS/1.0.0"/>' > "$settings_file"
else
  cp "$script_dir/maven-settings.xml" "$settings_file"
fi
echo "Using $repository for this job"

# later Java builds read the same settings file; Maven failures remain failures
mvn --batch-mode --non-recursive --settings "$settings_file" --file java/pom.xml validate
