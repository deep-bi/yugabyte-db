// Copyright (c) YugabyteDB, Inc.
//
// Licensed under the Apache License, Version 2.0 (the "License"); you may not use this file except
// in compliance with the License.  You may obtain a copy of the License at
//
// http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software distributed under the License
// is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express
// or implied.  See the License for the specific language governing permissions and limitations
// under the License.

#pragma once

#include <openssl/crypto.h>
#include <openssl/rand.h>

#include <string>

#include <squeasel.h>

#include "yb/gutil/strings/escaping.h"

#include "yb/util/curl_util.h"
#include "yb/util/scope_exit.h"
#include "yb/util/status_format.h"

namespace yb {

inline Status AddTestWebUser(
    const std::string& path, const char* realm, const std::string& user,
    EasyCurl* client = nullptr) {
  unsigned char bytes[16];
  char secret[2 * sizeof(bytes) + 1] = {};
  auto wipe = ScopeExit([&] {
    OPENSSL_cleanse(bytes, sizeof(bytes));
    OPENSSL_cleanse(secret, sizeof(secret));
  });
  SCHECK(RAND_bytes(bytes, sizeof(bytes)) == 1, InternalError, "Cannot generate test credentials");
  b2a_hex(bytes, secret, sizeof(bytes));
  SCHECK(sq_modify_passwords_file(path.c_str(), realm, user.c_str(), secret),
         IOError, "Cannot update test Digest file");
  return client ? client->SetAuthCreds(user, secret) : Status::OK();
}

} // namespace yb
