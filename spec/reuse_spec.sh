# shellcheck shell=sh
# shellcheck disable=SC2016,SC2034,SC2329
# SC2016: ShellSpec hooks and the hostile test strings need literal single-quoted code.
# SC2034: the variables are used by the spec blocks, which shellcheck cannot see.
# SC2329: the helper functions are invoked by ShellSpec, not by name.

# The examples write and read SPDX tags as test data, so the reuse tool must not
# read them as this file's own: the ignore comments below, and the pair at the
# end of the file, make it skip everything between them.
# REUSE-IgnoreStart

# Specs for reuse-annotate and reuse-lint. The scripts under test are the
# generated step commands, as hk runs them: `sh -o errexit -c <command>` in the
# repository root, with the settings in REPO_POLICY_PACK_REUSE_* variables. The reuse
# tool is on PATH when the spec runs under mise. The examples that need no
# header work build their own throwaway repository.

# build_steps: write the generated fix and check commands.
build_steps() {
  RU_DIR=$(mktemp -d)
  ru_ca="${REPO_POLICY_PACK_PKL_CA:-}"
  if [ -z "$ru_ca" ] && [ -f /root/.ccr/ca-bundle.crt ]; then ru_ca=/root/.ccr/ca-bundle.crt; fi
  for ru_pair in 'fix:annotate(new Options.ReuseOptions { copyright = "Adam Moss"; license = "Apache-2.0" }).fix:annotate.sh' 'check:lint.check:lint.sh'; do
    ru_expr=${ru_pair#*:}
    ru_expr=${ru_expr%:*}
    ru_file=${ru_pair##*:}
    if [ -n "$ru_ca" ]; then
      pkl eval --ca-certificates "$ru_ca" -f plain -x "$ru_expr" "$SHELLSPEC_PROJECT_ROOT/src/Reuse.pkl" >"$RU_DIR/$ru_file" 2>"$RU_DIR/$ru_file.err" || true
    else
      pkl eval -f plain -x "$ru_expr" "$SHELLSPEC_PROJECT_ROOT/src/Reuse.pkl" >"$RU_DIR/$ru_file" 2>"$RU_DIR/$ru_file.err" || true
    fi
  done
  RU_ANNOTATE="$RU_DIR/annotate.sh"
  RU_LINT="$RU_DIR/lint.sh"
}
drop_steps() { rm -rf "$RU_DIR"; }

prepare() {
  RU_REPO=$(new_repo)
  mkdir "$RU_REPO/LICENSES"
  cp "$SHELLSPEC_PROJECT_ROOT/LICENSES/Apache-2.0.txt" "$RU_REPO/LICENSES/"
  git -C "$RU_REPO" add LICENSES
  GIT_AUTHOR_DATE='2019-06-01T12:00:00' GIT_COMMITTER_DATE='2019-06-01T12:00:00' \
    git -C "$RU_REPO" commit --quiet -m base
}
cleanup() { rm -rf "$RU_REPO"; }

# put <name> <text>: a file in the repository, staged. The text is written
# with printf %b, so \n makes a line break.
put() {
  mkdir -p "$(dirname "$RU_REPO/$1")"
  printf '%b' "$2" >"$RU_REPO/$1"
  git -C "$RU_REPO" --literal-pathspecs add -- "$1"
}

# annotate: the fix command, with the default settings.
annotate() {
  (cd "$RU_REPO" && REPO_POLICY_PACK_REUSE_COPYRIGHT='Adam Moss' REPO_POLICY_PACK_REUSE_LICENSE='Apache-2.0' \
    REPO_POLICY_PACK_REUSE_STYLES='.pkl=cppsingle' run_hook -o errexit -c "$(cat "$RU_ANNOTATE")" </dev/null)
}

# annotate_with <copyright> <license> <styles>: the fix command, with the settings given.
annotate_with() {
  (cd "$RU_REPO" && REPO_POLICY_PACK_REUSE_COPYRIGHT=$1 REPO_POLICY_PACK_REUSE_LICENSE=$2 REPO_POLICY_PACK_REUSE_STYLES=$3 \
    run_hook -o errexit -c "$(cat "$RU_ANNOTATE")" </dev/null)
}

# lint: the check command.
lint() {
  (cd "$RU_REPO" && run_hook -o errexit -c "$(cat "$RU_LINT")" </dev/null)
}

# commit_at <date> <message>: commit what is staged, dated.
commit_at() {
  GIT_AUTHOR_DATE=$1 GIT_COMMITTER_DATE=$1 git -C "$RU_REPO" commit --quiet -m "$2"
}

# reuse_in_system_path: succeed when reuse is found with only the system
# directories and the one that holds git on PATH.
reuse_in_system_path() {
  PATH="$(dirname "$(command -v git)"):/usr/bin:/bin" command -v reuse >/dev/null 2>&1
}

YEAR=$(date +%Y)

Describe 'reuse-annotate'
  BeforeAll build_steps
  AfterAll drop_steps
  BeforeEach prepare
  AfterEach cleanup

  It 'generates the step commands'
    The path "$RU_ANNOTATE" should be file
    The contents of file "$RU_DIR/annotate.sh.err" should equal ''
    The contents of file "$RU_DIR/lint.sh.err" should equal ''
  End

  Describe 'headers'
    It 'writes the holder, the year, and the licence into a shell script'
      put a.sh 'echo hi\n'
      When call annotate
      The status should be success
      The stderr should include 'added a header to a.sh'
      The line 1 of contents of file "$RU_REPO/a.sh" should eq "# SPDX-FileCopyrightText: $YEAR Adam Moss"
    End

    It 'uses the style named by the styles setting for a Pkl file'
      put b.pkl 'x = 1\n'
      When call annotate
      The status should be success
      The stderr should include 'added a header to b.pkl'
      The line 1 of contents of file "$RU_REPO/b.pkl" should eq "// SPDX-FileCopyrightText: $YEAR Adam Moss"
    End

    It 'writes only the licence into a file that has a copyright and no licence'
      put c.sh '# SPDX-FileCopyrightText: 2001 Someone Else\n\necho hi\n'
      When call annotate
      The status should be success
      The stderr should include 'added a header to c.sh'
      The contents of file "$RU_REPO/c.sh" should include 'SPDX-License-Identifier: Apache-2.0'
      The contents of file "$RU_REPO/c.sh" should include 'SPDX-FileCopyrightText: 2001 Someone Else'
      The contents of file "$RU_REPO/c.sh" should not include 'Adam Moss'
    End

    It 'leaves a file that states its copyright and licence as it is'
      put d.sh '# SPDX-FileCopyrightText: 2001 Someone Else\n#\n# SPDX-License-Identifier: Apache-2.0\n\necho hi\n'
      When call annotate
      The status should be success
      The stderr should equal ''
      The line 1 of contents of file "$RU_REPO/d.sh" should eq '# SPDX-FileCopyrightText: 2001 Someone Else'
    End

    It 'leaves a file that REUSE.toml covers as it is'
      put REUSE.toml 'version = 1\n[[annotations]]\npath = "cover/**"\nprecedence = "closest"\nSPDX-FileCopyrightText = "2001 Someone"\nSPDX-License-Identifier = "Apache-2.0"\n'
      put cover/e.sh 'echo hi\n'
      When call annotate
      The status should be success
      The stderr should equal ''
      The line 1 of contents of file "$RU_REPO/cover/e.sh" should eq 'echo hi'
    End

    It 'handles a name with a space and a name that looks like a command'
      put 'with space.sh' 'echo hi\n'
      put 'a$(touch PWNED).sh' 'echo hi\n'
      When call annotate
      The status should be success
      The stderr should include 'added a header to with space.sh'
      The path "$RU_REPO/PWNED" should not be exist
      The line 1 of contents of file "$RU_REPO/with space.sh" should eq "# SPDX-FileCopyrightText: $YEAR Adam Moss"
    End

    It 'does nothing when nothing is staged'
      When call annotate
      The status should be success
      The stderr should equal ''
    End

    It 'does not stage the header it writes'
      put f.sh 'echo hi\n'
      annotated() { annotate 2>/dev/null; git -C "$RU_REPO" diff --name-only; }
      When call annotated
      The output should eq 'f.sh'
    End
  End

  Describe 'the year'
    It 'is the year of the commit that added a tracked file'
      put old.sh 'echo old\n'
      commit_at 2018-03-04T12:00:00 old
      printf 'echo more\n' >>"$RU_REPO/old.sh"
      git -C "$RU_REPO" add old.sh
      When call annotate
      The status should be success
      The stderr should include 'added a header to old.sh (2018)'
      The line 1 of contents of file "$RU_REPO/old.sh" should eq '# SPDX-FileCopyrightText: 2018 Adam Moss'
    End

    It 'follows a rename to the commit that added the file'
      put before.sh 'echo old\n'
      commit_at 2017-03-04T12:00:00 old
      git -C "$RU_REPO" mv before.sh after.sh
      When call annotate
      The status should be success
      The stderr should include 'added a header to after.sh (2017)'
    End
  End

  Describe 'locale'
    # The reuse tool translates its messages, and the script reads them. The
    # script sets LC_ALL=C and an empty LANGUAGE for the tool. gettext reads
    # LANGUAGE before the locale, so the translation can be tested without the
    # French locale installed, and the example skips when the tool has no
    # French catalogue for the message.
    untranslated() {
      ( cd "$RU_REPO" && ! LANGUAGE=fr LC_ALL=fr_FR.UTF-8 reuse lint-file -- t.sh 2>&1 | grep -q 'aucun' )
    }
    It 'adds a header even when the settings ask for French'
      put t.sh 'echo hi\n'
      Skip if 'reuse has no French translation of its messages here' untranslated
      french() {
        (cd "$RU_REPO" && LANGUAGE=fr LC_ALL=fr_FR.UTF-8 LANG=fr_FR.UTF-8 REPO_POLICY_PACK_REUSE_COPYRIGHT='Adam Moss' \
          REPO_POLICY_PACK_REUSE_LICENSE='Apache-2.0' REPO_POLICY_PACK_REUSE_STYLES='' \
          run_hook -o errexit -c "$(cat "$RU_ANNOTATE")" </dev/null)
      }
      When call french
      The status should be success
      The stderr should include 'added a header to t.sh'
      The line 1 of contents of file "$RU_REPO/t.sh" should eq "# SPDX-FileCopyrightText: $YEAR Adam Moss"
    End
  End

  Describe 'refusals'
    It 'refuses a file with unstaged changes and leaves it alone'
      put g.sh 'echo one\n'
      printf 'echo two\n' >>"$RU_REPO/g.sh"
      When call annotate
      The status should be failure
      The stderr should include 'g.sh has unstaged changes'
      The line 1 of contents of file "$RU_REPO/g.sh" should eq 'echo one'
    End

    It 'refuses a file that is covered by its header but has unstaged changes'
      put j.sh '# SPDX-FileCopyrightText: 2001 Someone Else\n#\n# SPDX-License-Identifier: Apache-2.0\n\necho one\n'
      commit_at 2019-06-01T12:00:00 covered
      printf 'echo two\n' >>"$RU_REPO/j.sh"
      git -C "$RU_REPO" add j.sh
      printf 'echo three\n' >>"$RU_REPO/j.sh"
      When call annotate
      The status should be failure
      The stderr should include 'j.sh has unstaged changes'
    End

    It 'refuses a file that REUSE.toml covers but that has unstaged changes'
      put REUSE.toml 'version = 1\n[[annotations]]\npath = "cover/**"\nprecedence = "closest"\nSPDX-FileCopyrightText = "2001 Someone"\nSPDX-License-Identifier = "Apache-2.0"\n'
      put cover/k.sh 'echo one\n'
      printf 'echo two\n' >>"$RU_REPO/cover/k.sh"
      When call annotate
      The status should be failure
      The stderr should include 'cover/k.sh has unstaged changes'
    End

    It 'reads a name that looks like a glob as a name and not as a pattern'
      # i.sh is tracked with unstaged edits and is not staged. [id].sh is a
      # pathspec that would match it, so a pathspec check would refuse the
      # staged file for the edits of another.
      put i.sh '# SPDX-FileCopyrightText: 2001 Someone Else\n#\n# SPDX-License-Identifier: Apache-2.0\n\necho one\n'
      commit_at 2019-06-01T12:00:00 covered
      printf 'echo two\n' >>"$RU_REPO/i.sh"
      put '[id].sh' 'echo hi\n'
      When call annotate
      The status should be success
      The stderr should include 'added a header to [id].sh'
    End

    It 'refuses a file whose comment style is unknown, and names it'
      put notes.unknownext 'plain\n'
      When call annotate
      The status should be failure
      The stderr should include 'notes.unknownext has a comment style that reuse does not know'
      The contents of file "$RU_REPO/notes.unknownext" should eq 'plain'
    End

    It 'annotates the other files when one is refused'
      put notes.unknownext 'plain\n'
      put h.sh 'echo hi\n'
      When call annotate
      The status should be failure
      The stderr should include 'notes.unknownext has a comment style'
      The stderr should include 'added a header to h.sh'
    End

    It 'fails, with the output of reuse, when reuse cannot read REUSE.toml'
      put REUSE.toml 'garbage = [\n'
      put l.sh 'echo hi\n'
      When call annotate
      The status should be failure
      The stderr should include 'reuse could not check l.sh'
      The stderr should include 'could not be parsed'
      The contents of file "$RU_REPO/l.sh" should eq 'echo hi'
    End

    It 'annotates a file whose name holds .license and passes'
      put my.licensed.sh 'echo hi\n'
      When call annotate
      The status should be success
      The stderr should include 'added a header to my.licensed.sh'
      The path "$RU_REPO/my.licensed.sh.license" should not be exist
      The line 1 of contents of file "$RU_REPO/my.licensed.sh" should eq "# SPDX-FileCopyrightText: $YEAR Adam Moss"
    End

    It 'writes a licence file for a binary file, names it, and fails'
      put image.bin '\000\001\002'
      When call annotate
      The status should be failure
      The stderr should include 'reuse wrote image.bin.license beside it'
      The path "$RU_REPO/image.bin.license" should be file
      The contents of file "$RU_REPO/image.bin.license" should include "SPDX-FileCopyrightText: $YEAR Adam Moss"
    End

    It 'refuses a path that git writes in quoted form'
      put 'new
line.sh' 'echo hi\n'
      When call annotate
      The status should be failure
      The stderr should include 'is quoted by git'
    End

    It 'fails when the copyright holder is empty'
      When call annotate_with '' 'Apache-2.0' ''
      The status should be failure
      The stderr should include 'required settings'
    End

    It 'fails, naming the tool, when reuse is not installed'
      Skip if 'reuse is in a system directory' reuse_in_system_path
      put i.sh 'echo hi\n'
      no_reuse() {
        (cd "$RU_REPO" && PATH="$(dirname "$(command -v git)"):/usr/bin:/bin" REPO_POLICY_PACK_REUSE_COPYRIGHT='Adam Moss' \
          REPO_POLICY_PACK_REUSE_LICENSE='Apache-2.0' REPO_POLICY_PACK_REUSE_STYLES='' \
          run_hook -o errexit -c "$(cat "$RU_ANNOTATE")" </dev/null)
      }
      When call no_reuse
      The status should be failure
      The stderr should include 'the reuse tool is not installed'
    End
  End
End

Describe 'reuse-lint'
  BeforeAll build_steps
  AfterAll drop_steps
  BeforeEach prepare
  AfterEach cleanup

  It 'passes a compliant tree'
    put REUSE.toml 'version = 1\n[[annotations]]\npath = "**"\nprecedence = "closest"\nSPDX-FileCopyrightText = "2001 Someone"\nSPDX-License-Identifier = "Apache-2.0"\n'
    put a.sh 'echo hi\n'
    When call lint
    The status should be success
  End

  It 'fails a file with no copyright or licence and says how to fix it'
    put a.sh 'echo hi\n'
    When call lint
    The status should be failure
    The stderr should include 'a.sh'
    The stderr should include 'the tree is not REUSE compliant'
  End

  It 'fails a licence with no text under LICENSES'
    git -C "$RU_REPO" rm --quiet -f LICENSES/Apache-2.0.txt
    put b.sh '# SPDX-FileCopyrightText: 2001 Someone\n#\n# SPDX-License-Identifier: Apache-2.0\n\necho hi\n'
    When call lint
    The status should be failure
    The stderr should include 'Apache-2.0'
  End

  It 'prints the same report whatever the language settings are'
    put a.sh 'echo hi\n'
    lint_french() {
      (cd "$RU_REPO" && LANGUAGE=fr LC_ALL=fr_FR.UTF-8 LANG=fr_FR.UTF-8 run_hook -o errexit -c "$(cat "$RU_LINT")" </dev/null)
    }
    When call lint_french
    The status should be failure
    The stderr should include 'MISSING COPYRIGHT AND LICENSING INFORMATION'
  End

  It 'fails, naming the tool, when reuse is not installed'
    Skip if 'reuse is in a system directory' reuse_in_system_path
    no_reuse() {
      (cd "$RU_REPO" && PATH="$(dirname "$(command -v git)"):/usr/bin:/bin" run_hook -o errexit -c "$(cat "$RU_LINT")" </dev/null)
    }
    When call no_reuse
    The status should be failure
    The stderr should include 'the reuse tool is not installed'
  End
End

# REUSE-IgnoreEnd
