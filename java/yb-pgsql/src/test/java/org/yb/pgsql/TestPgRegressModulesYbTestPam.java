// Copyright (c) YugabyteDB, Inc.
//
// Licensed under the Apache License, Version 2.0 (the "License"), you may not use this file except
// in compliance with the License.  You may obtain a copy of the License at
//
// http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software distributed under the License
// is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express
// or implied.  See the License for the specific language governing permissions and limitations
// under the License.

package org.yb.pgsql;

import java.io.File;
import java.util.Arrays;

import org.junit.Assume;
import org.junit.BeforeClass;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.yb.YBTestRunner;
import org.yb.client.TestUtils;
import org.yb.util.ProcessUtil;

@RunWith(value = YBTestRunner.class)
public class TestPgRegressModulesYbTestPam extends BasePgRegressTest {
  @BeforeClass
  public static void requirePamBuild() throws Exception {
    String pgConfig = TestUtils.findBinary("../postgres/bin/pg_config");
    String libs = ProcessUtil.runProcess(Arrays.asList(pgConfig, "--libs"), 10);
    // match the build condition in yb_test_pam/Makefile
    Assume.assumeTrue("Requires a --with-pam build",
        Arrays.asList(libs.split("\\s+")).contains("-lpam"));
  }

  @Test
  public void schedule() throws Exception {
    runPgRegressTest(new File(TestUtils.getBuildRootDir(),
        "postgres_build/src/test/modules/yb_test_pam"), "yb_schedule");
  }
}
