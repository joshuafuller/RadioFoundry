-- SPDX-License-Identifier: MIT
-- Copyright (c) 2026 The RadioFoundry Authors
import Lake
open Lake DSL

package dmrfec

lean_lib DmrFec

@[default_target]
lean_exe dmrfec where
  root := `Main
