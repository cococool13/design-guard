#!/usr/bin/env bash
# taste-guard.sh — fail CI when shipped code violates hard taste bans
# (Lucide, Inter, Geist, tightly tracked Instrument Serif, Lorem ipsum,
# placeholder image URLs, or default purple/indigo Tailwind gradients).
# Lockfiles, dependency folders, license texts, and agent folders are skipped.
# build/, out/, docs/, and skills/ are skipped only at the repo root.
# Per-repo exceptions: .taste-allow (gitignore globs, plus "pattern:" regex lines).
set -euo pipefail

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  echo "usage: taste-guard.sh [ROOT]"
  exit 0
fi

if [[ $# -gt 1 ]]; then
  printf '::error::taste-guard: expected one directory, got %s\n' "$#" >&2
  exit 2
fi

ROOT="${1:-.}"
if [[ ! -d "$ROOT" ]]; then
  printf '::error::taste-guard: not a directory: %s\n' "$ROOT" >&2
  exit 2
fi

if ! command -v rg >/dev/null 2>&1; then
  printf '::error::taste-guard: ripgrep (rg) is not installed\n' >&2
  exit 2
fi

if ! command -v perl >/dev/null 2>&1; then
  printf '::error::taste-guard: perl is not installed\n' >&2
  exit 2
fi

cd "$ROOT"

# Validate .taste-allow pattern: lines up front (even on clean repos) in one rg call.
ALLOW_FILE=""
if [[ -f .taste-allow ]]; then
  ALLOW_FILE=".taste-allow"
  ALLOW_PATS=()
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    line="${line#"${line%%[![:space:]]*}"}"
    line="${line%"${line##*[![:space:]]}"}"
    [[ -z "$line" || "$line" == \#* ]] && continue
    if [[ "$line" == pattern:* ]]; then
      pat="${line#pattern:}"
      pat="${pat#"${pat%%[![:space:]]*}"}"
      pat="${pat%"${pat##*[![:space:]]}"}"
      [[ -n "$pat" ]] && ALLOW_PATS+=("$pat")
    fi
  done < .taste-allow

  if [[ ${#ALLOW_PATS[@]} -gt 0 ]]; then
    RG_ALLOW_ARGS=()
    for pat in "${ALLOW_PATS[@]}"; do
      RG_ALLOW_ARGS+=(-e "$pat")
    done
    set +e
    printf 'x\n' | rg -q "${RG_ALLOW_ARGS[@]}" >/dev/null 2>&1
    pat_status=$?
    set -e
    if [[ $pat_status -eq 2 ]]; then
      for pat in "${ALLOW_PATS[@]}"; do
        set +e
        printf 'x\n' | rg -q -e "$pat" >/dev/null 2>&1
        one_status=$?
        set -e
        if [[ $one_status -eq 2 ]]; then
          printf '::error file=.taste-allow::Invalid pattern: %s\n' "$pat"
          exit 2
        fi
      done
      printf '::error file=.taste-allow::Invalid pattern\n'
      exit 2
    fi
  fi
fi

# Unified exclude globs. Include globs always precede RG_GLOBS so excludes win.
RG_GLOBS=(
  --glob '!.git/**'
  --glob '!**/*.md'
  --glob '!**/*.mdx'
  --glob '!/docs/**'
  --glob '!**/node_modules/**'
  --glob '!**/dist/**'
  --glob '!/build/**'
  --glob '!**/.next/**'
  --glob '!/out/**'
  --glob '!**/.output/**'
  --glob '!**/.nuxt/**'
  --glob '!**/.svelte-kit/**'
  --glob '!**/.turbo/**'
  --glob '!**/.cache/**'
  --glob '!**/coverage/**'
  --glob '!**/target/**'
  --glob '!**/.build/**'
  --glob '!**/DerivedData/**'
  --glob '!**/.vercel/**'
  --glob '!**/storybook-static/**'
  --glob '!**/.pnp'
  --glob '!**/.pnp.*'
  --glob '!**/.pnp/**'
  --glob '!**/.yarn/**'
  --glob '!**/Pods/**'
  --iglob '!**/license'
  --iglob '!**/license.txt'
  --iglob '!**/licence'
  --iglob '!**/licence.txt'
  --iglob '!**/copying'
  --iglob '!**/copying.txt'
  --iglob '!**/notice'
  --iglob '!**/notice.txt'
  --iglob '!**/ofl'
  --iglob '!**/ofl.txt'
  --iglob '!**/ffl'
  --iglob '!**/ffl.txt'
  --iglob '!**/fonts/**/*ofl*.txt'
  --glob '!**/package-lock.json'
  --glob '!**/npm-shrinkwrap.json'
  --glob '!**/yarn.lock'
  --glob '!**/pnpm-lock.yaml'
  --glob '!**/bun.lock'
  --glob '!**/bun.lockb'
  --glob '!**/Cargo.lock'
  --glob '!**/Gemfile.lock'
  --glob '!**/poetry.lock'
  --glob '!**/uv.lock'
  --glob '!**/composer.lock'
  --glob '!**/Podfile.lock'
  --glob '!**/Package.resolved'
  --glob '!**/go.sum'
  --glob '!**/flake.lock'
  --glob '!**/pubspec.lock'
  --glob '!**/.claude/**'
  --glob '!**/.agents/**'
  --glob '!**/.cursor/**'
  --glob '!**/.gemini/**'
  --glob '!/skills/**'
  --glob '!**/vendor/**'
  --glob '!**/.design-guard/**'
  --glob '!**/.taste-allow'
  --glob '!**/.taste-allow.example'
)

# Candidate patterns compiled into ONE multi-pattern ripgrep scan.
# Every rule's exact extension filter and priority is resolved in a single pass.
FONT_TOKEN='\b(?:Inter(?:[ _]?Display|Variable)?|Geist(?:_Mono|[ _]?Mono)?)\b'
RG_PATTERNS=(
  -e "$FONT_TOKEN"
  -e '@fontsource(?:-variable)?/(?:inter|geist)(?:-mono)?'
  -e '(?:\bfrom|\bimport|\brequire)[[:space:]]*\(?[[:space:]]*['"'"'"]geist(?:/[^'"'"'"]*)?['"'"'"]'
  -e '(?:fonts\.(?:googleapis\.com|bunny\.net|gstatic\.com)|fonts\.cdnfonts\.com/css/|cdn\.jsdelivr\.net/|unpkg\.com/)[^[:space:]'"'"'"<>)]*\b(?:inter|geist)\b|rsms\.me/inter\b'
  -e 'url[[:space:]]*\([[:space:]]*['"'"'"]?[^)'"'"'"]*\b(?:inter|geist)\b'
  -e '['"'"'"](?:@fontsource(?:-variable)?/)?(?:inter|geist)(?:-mono)?['"'"'"]'
  -e '\b[Ll][Uu][Cc][Ii][Dd][Ee](?:[A-Z_]|\b)'
  -e 'Instrument[[:space:]]*Serif|instrument[_-]?serif|font-\[[^]]*Instrument'
  -e '(?i)\blorem[[:space:]]+ipsum\b|\bdolor[[:space:]]+sit[[:space:]]+amet\b|\bconsectetur[[:space:]]+adipiscing[[:space:]]+elit\b'
  -e '(?i)https?://(?:via\.placeholder\.com|placehold\.co|picsum\.photos|dummyimage\.com|placekitten\.com|loremflickr\.com|fakeimg\.pl|placehold\.it|source\.unsplash\.com/random)\b'
  -e '\b(?:from|to)-(?:purple|violet|indigo)-[0-9]{2,3}\b'
)

TMPDIR_SCAN=$(mktemp -d "${TMPDIR:-/tmp}/taste-guard.XXXXXX")
trap 'rm -rf "$TMPDIR_SCAN"' EXIT

# Run the single content scan and font-file scan in parallel.
set +e
rg -n -H -0 --no-heading --color never --hidden --no-ignore --no-ignore-vcs \
  "${RG_GLOBS[@]}" "${RG_PATTERNS[@]}" . \
  >"$TMPDIR_SCAN/hits" 2>"$TMPDIR_SCAN/hits.err" &
pid_hits=$!

rg --files --hidden --no-ignore --no-ignore-vcs --color never \
  --glob '*.[Tt][Tt][Ff]' --glob '*.[Oo][Tt][Ff]' --glob '*.[Ww][Oo][Ff][Ff]' \
  --glob '*.[Ww][Oo][Ff][Ff]2' --glob '*.[Tt][Tt][Cc]' --glob '*.[Ee][Oo][Tt]' \
  "${RG_GLOBS[@]}" . \
  >"$TMPDIR_SCAN/fonts" 2>"$TMPDIR_SCAN/fonts.err" &
pid_fonts=$!

wait "$pid_hits"
st_hits=$?
wait "$pid_fonts"
st_fonts=$?
set -e

if [[ $st_hits -eq 2 ]]; then
  printf '::error::taste-guard: ripgrep failed\n' >&2
  cat "$TMPDIR_SCAN/hits.err" >&2
  exit 2
fi
if [[ $st_fonts -eq 2 ]]; then
  printf '::error::taste-guard: ripgrep failed\n' >&2
  cat "$TMPDIR_SCAN/fonts.err" >&2
  exit 2
fi

# Zero-cost fast path: clean repo with no candidate hits or font files.
if [[ ! -s "$TMPDIR_SCAN/hits" && ! -s "$TMPDIR_SCAN/fonts" ]]; then
  echo "taste-guard: ok"
  exit 0
fi

# Single-process classifier, .taste-allow evaluator, Instrument Serif correlator,
# deduplicator, and deterministic emitter.
set +e
perl - "$TMPDIR_SCAN/hits" "$TMPDIR_SCAN/fonts" "$ALLOW_FILE" "$TMPDIR_SCAN" <<'PERL'
use strict;
use warnings;

my ($hits_path, $fonts_path, $allow_path, $tmpdir) = @ARGV;

my $FONT_NAME = qr/Inter(?:[ _]?Display|Variable)?|Geist(?:_Mono|[ _]?Mono)?/;
my $FONT      = qr/\b(?:$FONT_NAME)\b/;
my $SLUG      = qr/\b(?:inter|geist)\b/;

my $MSG_LUCIDE          = 'Lucide is banned. Use Phosphor (web) or SF Symbols (Swift).';
my $MSG_PKG             = 'Inter/Geist packages are banned.';
my $MSG_NEXT            = 'Inter/Geist via next/font is banned.';
my $MSG_URL             = 'Inter/Geist webfont loads are banned.';
my $MSG_FACE            = 'Inter/Geist in @font-face src is banned.';
my $MSG_CSS             = 'Inter/Geist in CSS font-family or --font is banned.';
my $MSG_TW              = 'Inter/Geist in a Tailwind font is banned.';
my $MSG_SWIFT           = 'Inter/Geist in SwiftUI is banned. Use SF Pro or SF Mono.';
my $MSG_MANIFEST        = 'Inter/Geist in a package manifest is banned.';
my $MSG_FONT            = 'Inter/Geist is banned.';
my $MSG_FONT_FILE       = 'Bundled Inter or Geist font file is banned. Use SF Pro on Apple, or a Fontshare face.';
my $MSG_INSTRUMENT_KERN = "Instrument Serif: don't use it as a tightly tracked hero face.";
my $MSG_LOREM           = 'Placeholder Lorem ipsum copy is banned. Use real product copy.';
my $MSG_PLACEHOLDER_IMG = 'Placeholder image URLs are banned. Use real project assets.';
my $MSG_PURPLE_GRAD     = 'Default purple/indigo gradient is banned. Use an intentional surface or accent.';

# Precompiled rule regexes.
my $RE_PKG_FS     = qr/\@fontsource(?:-variable)?\/(?:inter|geist)(?:-mono)?/;
my $RE_PKG_GEIST  = qr/(?:\bfrom|\bimport|\brequire)[[:space:]]*\(?[[:space:]]*['"]geist(?:\/[^'"]*)?['"]/;
my $RE_URL        = qr/(?:fonts\.(?:googleapis\.com|bunny\.net|gstatic\.com)|fonts\.cdnfonts\.com\/css\/|cdn\.jsdelivr\.net\/|unpkg\.com\/)[^[:space:]'"<>)]*(?:$FONT|$SLUG)|rsms\.me\/inter\b/;
my $RE_NEXT_IMP   = qr/import[[:space:]]+(?:type[[:space:]]+)?\{[^}]*(?:$FONT)[^}]*\}[[:space:]]*from[[:space:]]*['"]next\/font\/google['"]/;
my $RE_NEXT_CALL  = qr/\b(?:Inter|Geist_Mono|Geist)[[:space:]]*\(/;
my $RE_FACE       = qr/url[[:space:]]*\([[:space:]]*['"]?[^)'"]*(?:$FONT|$SLUG)|local[[:space:]]*\([[:space:]]*['"](?:$FONT)/;
my $RE_CSS_STYLE  = qr/(?:font-family[[:space:]]*:|(?:--|\$)font[A-Za-z0-9_-]*[[:space:]]*:|(?:^|[^A-Za-z_-])font[[:space:]]*:)[[:space:]]*[^;}{]{0,400}?(?:$FONT)/;
my $RE_CSS_JS     = qr/['"]?\bfontFamily['"]?[[:space:]]*:[[:space:]]*[`'"]?(?:$FONT)/;
my $RE_TW_CLASS   = qr/font-\[[[:space:]]*['"]?(?:$FONT)|\[font-family:[[:space:]]*['"]?(?:$FONT)/;
my $RE_SWIFT      = qr/(?:\.custom|(?:UI|NS)Font)[[:space:]]*\([[:space:]]*(?:name[[:space:]]*:[[:space:]]*)?['"](?:$FONT)|CTFontCreateWithName[[:space:]]*\([[:space:]]*['"](?:$FONT)/;
my $RE_LUCIDE     = qr/\b[Ll][Uu][Cc][Ii][Dd][Ee](?:[A-Z_]|\b)/;
my $RE_MANI_SLUG  = qr/['"](?:\@fontsource(?:-variable)?\/)?(?:inter|geist)(?:-mono)?['"]/;
my $RE_FONT_GEN   = qr/['"](?:$FONT)\b|(?:^|[^A-Za-z0-9_])(?:$FONT_NAME),/;
my $RE_INST_SERIF = qr/Instrument[[:space:]]*Serif|instrument[_-]?serif|font-\[[^]]*Instrument/;
my $RE_NEG_KERN   = qr/letter-spacing[[:space:]]*:[[:space:]]*-|tracking-tighter|tracking-\[[-]/;
my $RE_LOREM      = qr/\blorem[[:space:]]+ipsum\b|\bdolor[[:space:]]+sit[[:space:]]+amet\b|\bconsectetur[[:space:]]+adipiscing[[:space:]]+elit\b/i;
my $RE_PH_IMG     = qr/https?:\/\/(?:via\.placeholder\.com|placehold\.co|picsum\.photos|dummyimage\.com|placekitten\.com|loremflickr\.com|fakeimg\.pl|placehold\.it|source\.unsplash\.com\/random)\b/i;

my $P_CORE        = qr/(?:purple|violet|indigo)-[0-9]{2,3}/;
my $P_PAIR        = qr/(?:purple|violet|indigo|fuchsia|pink)-[0-9]{2,3}/;
my $RE_PURPLE     = qr/\bfrom-$P_CORE\b[^"'`]*\bto-$P_PAIR\b|\bfrom-$P_PAIR\b[^"'`]*\bto-$P_CORE\b|\bto-$P_CORE\b[^"'`]*\bfrom-$P_PAIR\b|\bto-$P_PAIR\b[^"'`]*\bfrom-$P_CORE\b/;
my $RE_FONT_BASE  = qr/^(?:Inter(?:Variable|Display)?|Geist(?:Mono)?|inter|geist)(?:[^a-z].*)?$/;

# Extension / filename sets matching each rule's scope.
my %EXT_STYLE  = map { $_ => 1 } qw(css scss sass less pcss vue svelte astro html htm);
my %EXT_JS_UI  = map { $_ => 1 } qw(ts tsx js jsx mjs cjs vue svelte astro);
my %EXT_INST   = map { $_ => 1 } qw(css scss sass less pcss vue svelte astro html htm ts tsx js jsx mjs cjs);
my %EXT_LOREM  = map { $_ => 1 } qw(tsx jsx ts js mjs cjs vue svelte astro html htm swift json);
my %EXT_PH_IMG = map { $_ => 1 } qw(tsx jsx ts js mjs cjs vue svelte astro html htm css scss swift json);
my %EXT_PURPLE = map { $_ => 1 } qw(tsx jsx ts js mjs cjs vue svelte astro html htm css scss);

# Parse .taste-allow (gitignore globs + pattern: regex lines).
my @allow_rules;
my @allow_patterns;

sub glob_to_regex {
  my ($pat) = @_;
  my $dir_only = ($pat =~ s{/$}{}) ? 1 : 0;
  my $anchored = 0;
  if ($pat =~ s{^/}{}) {
    $anchored = 1;
  } elsif ($pat =~ m{/}) {
    $anchored = 1;
  }
  my $re  = '';
  my $i   = 0;
  my $len = length($pat);
  while ($i < $len) {
    my $c = substr($pat, $i, 1);
    if ($c eq '*') {
      if ($i + 1 < $len && substr($pat, $i + 1, 1) eq '*') {
        $i += 2;
        if ($i < $len && substr($pat, $i, 1) eq '/') {
          $i++;
          $re .= '(?:.*/)?';
        } else {
          $re .= '.*';
        }
      } else {
        $i++;
        $re .= '[^/]*';
      }
    } elsif ($c eq '?') {
      $i++;
      $re .= '[^/]';
    } else {
      $i++;
      $re .= quotemeta($c);
    }
  }
  $re = $anchored ? "^$re" : "^(?:.*/)?$re";
  if ($dir_only) {
    $re .= '/.+';
  } elsif ($re !~ /\.\*$/) {
    $re .= '(?:/.*)?';
  }
  return qr/$re$/;
}

if (defined $allow_path && $allow_path ne '' && -f $allow_path) {
  open my $afh, '<', $allow_path or die "cannot open $allow_path: $!\n";
  while (my $line = <$afh>) {
    $line =~ s/\r?\n$//;
    $line =~ s/^\s+|\s+$//g;
    next if $line eq '' || $line =~ /^#/;
    if ($line =~ /^pattern:(.*)$/) {
      my $pat = $1;
      $pat =~ s/^\s+|\s+$//g;
      push @allow_patterns, $pat if $pat ne '';
    } else {
      my $neg = ($line =~ s/^!//) ? 1 : 0;
      next if $line eq '';
      push @allow_rules, [ glob_to_regex($line), $neg ];
    }
  }
  close $afh;
}

my %skip_cache;
sub path_skipped {
  my ($path) = @_;
  return 0 unless @allow_rules;
  return $skip_cache{$path} if exists $skip_cache{$path};
  my $ignored = 0;
  for my $rule (@allow_rules) {
    if ($path =~ $rule->[0]) {
      $ignored = $rule->[1] ? 0 : 1;
    }
  }
  return $skip_cache{$path} = $ignored;
}

my %seen;
my @candidates;
my %inst_files;
my @inst_order;

sub add_hit {
  my ($file, $lineno, $cat, $msg, $text) = @_;
  my $key = "$file\0$lineno\0$cat";
  return if $seen{$key}++;
  push @candidates, [ $file, $lineno, $cat, $msg, $text ];
}

# 1. Process single-pass content hits (NUL-separated filename).
if (-s $hits_path) {
  open my $hfh, '<', $hits_path or die "cannot open $hits_path: $!\n";
  while (my $raw = <$hfh>) {
    $raw =~ s/\r?\n$//;
    my $nul = index($raw, "\0");
    next if $nul < 0;
    my $file = substr($raw, 0, $nul);
    my $rest = substr($raw, $nul + 1);
    $file =~ s{^\./}{};
    next if path_skipped($file);

    my ($lineno, $text) = split(/:/, $rest, 2);
    next unless defined $lineno && $lineno =~ /^[0-9]+$/;
    $text = '' unless defined $text;

    my ($base) = ($file =~ m{([^/]+)$});
    $base = $file unless defined $base;
    my $ext = ($base =~ /\.([^.]+)$/) ? lc($1) : '';
    my $is_tw_cfg   = ($base =~ /^tailwind\.config\./) ? 1 : 0;
    my $is_pkg_json = ($base eq 'package.json') ? 1 : 0;
    my $is_pkg_sw   = ($base eq 'Package.swift') ? 1 : 0;
    my $is_podspec  = ($ext eq 'podspec') ? 1 : 0;

    # Category: font (strict priority order; first match wins for this line).
    if ($text =~ $RE_PKG_FS || $text =~ $RE_PKG_GEIST) {
      add_hit($file, $lineno, 'font', $MSG_PKG, $text);
    } elsif ($text =~ $RE_URL) {
      add_hit($file, $lineno, 'font', $MSG_URL, $text);
    } elsif ($text =~ $RE_NEXT_IMP || $text =~ $RE_NEXT_CALL) {
      add_hit($file, $lineno, 'font', $MSG_NEXT, $text);
    } elsif ($text =~ $RE_FACE) {
      add_hit($file, $lineno, 'font', $MSG_FACE, $text);
    } elsif ($EXT_STYLE{$ext} && $text =~ $RE_CSS_STYLE) {
      add_hit($file, $lineno, 'font', $MSG_CSS, $text);
    } elsif ($EXT_JS_UI{$ext} && $text =~ $RE_CSS_JS) {
      add_hit($file, $lineno, 'font', $MSG_CSS, $text);
    } elsif ($text =~ $RE_TW_CLASS || ($is_tw_cfg && $text =~ $FONT)) {
      add_hit($file, $lineno, 'font', $MSG_TW, $text);
    } elsif ($ext eq 'swift' && $text =~ $RE_SWIFT) {
      add_hit($file, $lineno, 'font', $MSG_SWIFT, $text);
    } elsif (($is_pkg_json || $is_podspec) && $text =~ $RE_MANI_SLUG) {
      add_hit($file, $lineno, 'font', $MSG_MANIFEST, $text);
    } elsif (($is_pkg_json || $is_pkg_sw || $is_podspec) && $text =~ $FONT) {
      add_hit($file, $lineno, 'font', $MSG_MANIFEST, $text);
    } elsif ($text =~ $RE_FONT_GEN) {
      add_hit($file, $lineno, 'font', $MSG_FONT, $text);
    }

    # Category: lucide
    if ($text =~ $RE_LUCIDE) {
      add_hit($file, $lineno, 'lucide', $MSG_LUCIDE, $text);
    }

    # Category: instrument-serif (record first match per eligible file)
    if ($EXT_INST{$ext} && $text =~ $RE_INST_SERIF) {
      if (!exists $inst_files{$file}) {
        $inst_files{$file} = [ $lineno, $text ];
        push @inst_order, $file;
      }
    }

    # Category: lorem
    if ($EXT_LOREM{$ext} && $text =~ $RE_LOREM) {
      add_hit($file, $lineno, 'lorem', $MSG_LOREM, $text);
    }

    # Category: placeholder-img
    if ($EXT_PH_IMG{$ext} && $text =~ $RE_PH_IMG) {
      add_hit($file, $lineno, 'placeholder-img', $MSG_PLACEHOLDER_IMG, $text);
    }

    # Category: purple-grad
    if ($EXT_PURPLE{$ext} && $text =~ $RE_PURPLE) {
      add_hit($file, $lineno, 'purple-grad', $MSG_PURPLE_GRAD, $text);
    }
  }
  close $hfh;
}

# 2. Instrument Serif two-signal check (only reads files that matched signal A).
for my $file (@inst_order) {
  open my $ffh, '<', $file or next;
  my $has_neg = 0;
  while (my $l = <$ffh>) {
    if ($l =~ $RE_NEG_KERN) {
      $has_neg = 1;
      last;
    }
  }
  close $ffh;
  if ($has_neg) {
    my ($lineno, $text) = @{ $inst_files{$file} };
    add_hit($file, $lineno, 'instrument-serif', $MSG_INSTRUMENT_KERN, $text);
  }
}

# 3. Bundled font files check.
if (-s $fonts_path) {
  open my $ffh, '<', $fonts_path or die "cannot open $fonts_path: $!\n";
  while (my $file = <$ffh>) {
    $file =~ s/\r?\n$//;
    next if $file eq '';
    $file =~ s{^\./}{};
    next if path_skipped($file);
    my ($base) = ($file =~ m{([^/]+)$});
    $base = $file unless defined $base;
    if ($base =~ $RE_FONT_BASE) {
      add_hit($file, 1, 'font-file', $MSG_FONT_FILE, '');
    }
  }
  close $ffh;
}

# 4. Batch-filter candidate line texts against .taste-allow pattern: lines via ONE rg call.
if (@candidates && @allow_patterns) {
  my $texts_file = "$tmpdir/cand_texts";
  open my $tfh, '>', $texts_file or die "cannot write $texts_file: $!\n";
  for my $c (@candidates) {
    my $t = $c->[4];
    $t =~ tr/\r\n/  /;
    print $tfh "$t\n";
  }
  close $tfh;

  my @cmd = ('rg', '-n', '--color', 'never', '--no-filename');
  for my $pat (@allow_patterns) {
    push @cmd, '-e', $pat;
  }
  push @cmd, $texts_file;

  my %allowed_idx;
  open my $rfh, '-|', @cmd or die "cannot run rg: $!\n";
  while (my $line = <$rfh>) {
    if ($line =~ /^([0-9]+):/) {
      $allowed_idx{$1 - 1} = 1;
    }
  }
  close $rfh;

  my @kept;
  for my $i (0 .. $#candidates) {
    # Font-file hits have no line text, so pattern: never suppresses them.
    next if $candidates[$i]->[2] ne 'font-file' && $allowed_idx{$i};
    push @kept, $candidates[$i];
  }
  @candidates = @kept;
}

# 5. Deterministic ordering and output.
my %cat_rank = (
  'font'             => 1,
  'font-file'        => 2,
  'lucide'           => 3,
  'instrument-serif' => 4,
  'lorem'            => 5,
  'placeholder-img'  => 6,
  'purple-grad'      => 7,
);

@candidates = sort {
  $a->[0] cmp $b->[0]
    || $a->[1] <=> $b->[1]
    || ($cat_rank{$a->[2]} // 99) <=> ($cat_rank{$b->[2]} // 99)
} @candidates;

if (@candidates) {
  for my $c (@candidates) {
    printf "::error file=%s,line=%d::%s\n", $c->[0], $c->[1], $c->[3];
  }
  printf STDERR "taste-guard: %d banned hit(s)\n", scalar(@candidates);
  exit 1;
}

print "taste-guard: ok\n";
exit 0;
PERL
exit $?
