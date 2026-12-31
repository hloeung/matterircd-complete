#
# Supports Mattermost, Matrix, Slack, Microsoft Teams (MSTeams), Google Chat,
# and Rocket.Chat bridges in matterircd.
#
# For the full matterircd_complete experience, your matterircd.toml
# should have SuffixContext=true, ThreadContext="mattermost" (or
# "matrix" / "slack" / "msteams" / "googlechat" / "rocketchat"), and Unicode=true.
#
# Add it to ~/.irssi/scripts/autorun, or:
#
#   /script load ~/.irssi/scripts/matterircd_complete.pl
#   /set matterircd_complete_networks <...>
#
# NOTE: It is important to set which networks to enable plugin for per
# above ^.
#
# Bind message/thread ID completion to a key to make it easier to
# reply to threads:
#
#   /bind ^G /message_thread_id_search
#
# Bind searching with /last message/thread ID completion to a key to make it
# easier to see what you're replying to:
#
#   /bind meta-g command message_thread_id_last
#
# Also bind to insert nicknames:
#
#   /bind ^F /nicknames_search
#
# (Or pick your own shortcut keys to bind to).
#
# Then:
#
#   Ctrl+g - Insert latest message/thread ID.
#   Ctrl+c - Abort inserting message/thread ID. Also clears existing.
#
#   @@+TAB / >@@+TAB (or ><N><l|w|c>@@+TAB) to tab auto-complete message/thread ID.
#   @ +TAB to tab auto-complete IRC nick. Active users appear first.
#
# By default, message/thread IDs are shortened to the first few
# characters (default 5, preserving any leading $ on legacy Matrix IDs).
# It is also colorized to make it easier to follow threaded
# conversations. To disable client-side shortening (for example, when
# using server-side ShortenThreadID in matterircd.toml), use:
#
#   /set matterircd_complete_shorten_message_thread_id 0
#
# To disable matterircd_complete's internal thread coloring (for example,
# when using server-side ThreadContextColor in matterircd.toml), use:
#
#   /set matterircd_complete_thread_id_colors OFF
#
# To disable matterircd_complete's client-side replied-thread highlighting
# and tracking (for example, when using server-side HighlightRepliedThreads
# in matterircd.toml), use:
#
#   /set matterircd_complete_add_nick_replied OFF
#
# Use the dump commands to show the contents of the cache:
#
#   /matterircd_complete_msgthreadid_cache_dump
#   /matterircd_complete_nick_cache_dump
#
# (You can bind these to keys).
#
# To increase or decrease the size of the cache, use:
#
#   /set matterircd_complete_message_thread_id_cache_size 50
#   /set matterircd_complete_nick_cache_size 20
#
# The cache is saved to ~/.irssi/matterircd_complete.cache when the
# script is unloaded or irssi exits, and automatically every 15 minutes
# so it also survives irssi crashing or being killed. To change how often
# (in minutes), or to disable the automatic save with 0:
#
#   /set matterircd_complete_autosave_interval 30
#
# To save the cache to disk right now:
#
#   /matterircd_complete_cache_save
#
# To ignore specific nicks in autocomplete:
#
#   /set matterircd_complete_nick_ignore somebot anotherbot
#
# Bind the last message permalink to a key to quickly get the URL:
#
#   /bind ^P /matterircd_complete_last_message_permalink
#
# Then Ctrl+p prints the permalink(s) for the last message in the
# current channel, e.g.:
#
#   Thread ID: https://mattermost.example.com/team/pl/5nsmwg844irjppej...
#   Message ID: https://mattermost.example.com/team/pl/79w7u...
#
# Configure the base URL for permalinks:
#
#   /set matterircd_complete_permalink_base_url https://mattermost.example.com/team/pl/
#
# Bind a scrollback request to a key to replay the last N messages:
#
#   /bind ^R /matterircd_complete_scrollback
#
# This sends a scrollback request to matterircd for the current channel.
# The number of lines defaults to matterircd_complete_scrollback_lines (default 5).
# You can also pass a count directly: /scrollback 10
#
#   /set matterircd_complete_scrollback_lines 5
#   /set matterircd_complete_service_account_nick mattermost  # or matrix / slack / msteams / googlechat / rocketchat
#
# Add the private-channel indicator to the statusbar:
#
#   /statusbar window add -alignment left -priority 15 matterircd_private
#   /save
#
# You might want to add `-after window_empty` as well.
#
# Add the +typing IRCv3 message-tags to the statusbar:
#
#   /statusbar window add -alignment left -priority 15 matterircd_typing
#   /save
#
# You mightwant to add `-before act` (or `lag`) as well.
#
# To send +typing events, enable:
#
#  /set matterircd_send_typing ON
#
# Add the DM topic to the topic/header statusbar:
#
#   Ensure topic bar stays visible in queries:
#     /statusbar topic visible always
#
#   Add item to statusbar:
#     /statusbar topic add -alignment left -priority 100 matterircd_dm_topic
#     /save
#
# Add showing live message thread preview:
#
#   Next to input prompt:
#     /statusbar prompt add -before input -priority 100 matterircd_thread
#     /save
#
#   Or next to message-tags (Use matterircd_thread for short and matterircd_thread_full for full message IDs)::
#     /statusbar window add -alignment left -priority 15 matterircd_thread_full
#     /save

use strict;
use warnings;
use Cwd ();
use Fcntl qw(O_WRONLY O_CREAT O_EXCL);

require Irssi::TextUI;
require Irssi;

# Enable for debugging purposes only.
# use Data::Dumper;

our $VERSION = '2.00-dev';  # 0db0537f7a35c998
our %IRSSI = (
    name        => 'Matterircd Tab Auto Complete',
    description => 'Adds tab completion for Matterircd message threads',
    authors     => 'Haw Loeung',
    contact     => 'hloeung/Freenode',
    license     => 'GPL',
);

my $KEY_CTRL_C = 3;
my $KEY_CTRL_U = 21;
my $KEY_ESC    = 27;
my $KEY_RET    = 13;
my $KEY_SPC    = 32;
my $KEY_B      = 66;
my $KEY_O      = 79;

Irssi::settings_add_str('matterircd_complete', 'matterircd_complete_networks', '');
Irssi::settings_add_str('matterircd_complete', 'matterircd_complete_nick_ignore', '');
Irssi::settings_add_str('matterircd_complete', 'matterircd_complete_channel_dont_ignore', '');
Irssi::settings_add_str('matterircd_complete', 'matterircd_complete_permalink_base_url', 'https://mattermost.example.com/team/pl/');


sub _wi_print {
    my ($wi, $msg) = @_;

    if ($wi) {
        $wi->print($msg);
    } else {
        Irssi::print($msg);
    }
}

#==============================================================================
my %color_config;

# Taken from nickcolor_expando irssi script
# These are all the colors, sorted by main color class
# To display and select colors you want/want to avoid based on your background, use /cubes_text from cubes.pl
my @all_colors = (
    qw[20 30 40 50 04 66 0C 61 60 67 6L], # RED
    qw[37 3D 36 4C 46 5C 56 6C 6J 47 5D 6K 6D 57 6E 5E 4E 4K 4J 5J 4D 5K 6R], # ORANGE
    qw[3C 4I 5I 6O 6I 06 4O 5O 3U 0E 5U 6U 6V 6P 6Q 6W 5P 4P 4V 4W 5W 4Q 5Q 5R 6Y 6X], # YELLOW
    qw[26 2D 2C 3I 3O 4U 5V 2J 3V 3P 3J 5X], # YELLOW-GREEN
    qw[16 1C 2I 2U 2O 1I 1O 1V 1P 02 0A 1U 2V 4X], # GREEN
    qw[1D 1J 1Q 1W 1X 2Y 2S 2R 3Y 3Z 3S 3R 2K 3K 4S 5Z 5Y 4R 3Q 2Q 2X 2W 3X 3W 2P 4Y], # GREEN-TURQUOIS
    qw[17 1E 1L 1K 1R 1S 03 1M 1N 1T 0B 1Y 1Z 2Z 4Z], # TURQUOIS
    qw[28 2E 18 1F 19 1G 1A 1B 1H 2N 2H 09 3H 3N 2T 3T 2M 2G 2A 2F 2L 3L 3F 4M 3M 3G 29 4T 5T], # LIGHT-BLUE
    qw[22 33 44 0D 45 5B 6A 5A 5H 3B 4H 3A 4G 39 4F 6S 6T 5L 5N], # VIOLET
    qw[21 32 42 53 63 52 43 34 35 55 65 6B 4B 4A 48 5G 6H 5M 6M 6N], # PINK
    qw[38 31 05 64 54 41 51 62 69 68 59 5F 6F 58 49 6G], # ROSE
    qw[11 12 23 25 24 13 14 01 15 2B 4N], # DARK-BLUE
    qw[7A 00 10 7B 7C 7D 7E 7G 7F], # DARK-GRAY
    qw[7H 7I 27 7K 7J 08 7L 3E 7O 7Q 7N 7M 7P], # GRAY
    qw[7S 7T 7R 4L 7W 7U 7V 5S 07 7X 6Z 0F], # LIGHT-GRAY
);
# These are the colors unwanted with a dark theme
my @dark_theme_unwanted = (
    qw[11 12 23 25 24 13 14 01 15 2B 4N], # DARK-BLUE
    qw[7A 00 10 7B 7C 7D 7E 7G 7F], # DARK-GRAY
    qw[7H 7I 27 7K 7J 08 7L 3E 7O 7Q 7N 7M 7P], # GRAY
    qw[7S 7T 7R 4L 7W 7U 7V 5S 07 7X 6Z 0F], # LIGHT-GRAY
);
# These are the colors unwanted with a light theme
my @solarized_light_theme_unwanted = (
    qw[4U 4V 4W 4X 4Y 4Z 5U 5V 5W 5X 5Y 5Z 6U 6V 6W 6X 6Y 6Z 6O 6P 6Q 6R 6S 6T], # too light flashy colors
    qw[7T 7U 7V 7W 7X 07 7R 7S 7T 7U 7V 7W 7X 7B 7C 7D 7E 7F 7H 7I 7J 7K 7M 7N 7O 7P], # too light grayscales
    qw[5S 4L 7Q 5T 4T 4M 5M 6M 6N 1Z 2Z 1Y 2X 2W 3X 3W 1U 2V 1X 2Y 3V 3Z 3Y 2U], # hand picked too light + redundant
);

# Disable internal thread coloring to preserve and reuse server-sent IRC
# thread colors from matterircd (ThreadContextColor).
Irssi::settings_add_bool('matterircd_complete', 'matterircd_complete_thread_id_colors', 1);
Irssi::settings_add_int('matterircd_complete', 'matterircd_complete_thread_id_color', -1);
# Default color theme to none, so we use all available colors.
Irssi::settings_add_str('matterircd_complete', 'matterircd_complete_thread_id_color_theme', '');
Irssi::settings_add_bool('matterircd_complete', 'matterircd_complete_thread_id_allow_bold', 0);
Irssi::settings_add_bool('matterircd_complete', 'matterircd_complete_thread_id_allow_italic', 0);
Irssi::settings_add_bool('matterircd_complete', 'matterircd_complete_thread_id_allow_underline', 0);
# Allowed colors will be applied first
# These can be a list of 20 30 40 50 5F colors, or without spaces 203040505F
Irssi::settings_add_str('matterircd_complete', 'matterircd_complete_thread_id_allowed_colors', '');
Irssi::settings_add_str('matterircd_complete', 'matterircd_complete_thread_id_unwanted_colors', '');
$color_config{'color_theme'} = '';
$color_config{'allowed_colors'} = '';
$color_config{'unwanted_colors'} = '';
my $COLOR_CONFIG_INITIALIZED = 0;
# Initialize
my @thread_id_selected_colors = ();
# Server-sent IRC 99-color codes (00-98) seen per channel/query and thread/post ID.
my %MSGTHREADID_SERVER_COLOR;

# Mapping from standard IRC 99-color codes (00-98) to Irssi format codes
# matching Irssi's mirc_colors / mirc_colors24 tables (gui-printtext.c).
my @MIRC16_TO_FORMAT = qw(%W %k %b %g %R %r %m %y %Y %G %c %C %B %M %K %w);
my @MIRC_EXT_XCOLOR = (
    qw[20 36 3C 26 16 1D 17 18 11 22 21 31],
    qw[30 46 4I 2C 1C 1J 1E 19 12 33 32 41],
    qw[40 56 5O 3I 1I 1X 1L 1H 13 45 43 51],
    qw[60 6C 6U 4U 1U 2Y 1Z 2N 15 5B 65 62],
    qw[67 6J 6V 5V 2V 3Y 2Z 3N 2B 5H 6B 69],
    qw[6L 6R 6X 5X 4X 4Y 4Z 4T 4N 5N 6N 6G],
    qw[10 7B 7D 7F 7H 7J 7M 7P 7S 7W 6Z],
);
my @MIRC_EXT_HEX = (
    qw[470000 472100 474700 324700 004700 00472C 004747 002747 000047 2E0047 470047 47002A],
    qw[740000 743A00 747400 517400 007400 007449 007474 004074 000074 4B0074 740074 740045],
    qw[B50000 B56300 B5B500 7DB500 00B500 00B571 00B5B5 0063B5 0000B5 7500B5 B500B5 B5006B],
    qw[FF0000 FF8C00 FFFF00 B2FF00 00FF00 00FFA0 00FFFF 008CFF 0000FF A500FF FF00FF FF0098],
    qw[FF5959 FFB459 FFFF71 CFFF60 6FFF6F 65FFC9 6DFFFF 59B4FF 5959FF C459FF FF66FF FF59BC],
    qw[FF9C9C FFD39C FFFF9C E2FF9C 9CFF9C 9CFFDB 9CFFFF 9CD3FF 9C9CFF DC9CFF FF9CFF FF94D3],
    qw[000000 131313 282828 363636 4D4D4D 656565 818181 9F9F9F BCBCBC E2E2E2 FFFFFF],
);

# Rely on message/thread IDs stored in message cache so we can shorten
# to save on screen real-estate.
Irssi::settings_add_int('matterircd_complete', 'matterircd_complete_shorten_message_thread_id', 5);
Irssi::settings_add_int('matterircd_complete', 'matterircd_complete_message_thread_id_min', 0);
Irssi::settings_add_bool('matterircd_complete', 'matterircd_complete_shorten_message_thread_id_hide_prefix', 1);
Irssi::settings_add_str('matterircd_complete', 'matterircd_complete_override_reply_prefix', '↪');

# Cached hot-path settings, refreshed on startup and setup changed/reread.
my $CFG_OVERRIDE_REPLY_PREFIX     = '↪';
my $CFG_THREAD_ID_COLORS          = 1;
my $CFG_THREAD_ID_COLOR           = -1;
my $CFG_FIXED_COLOR_IRC           = '';
my $CFG_FIXED_COLOR_FMT           = '';
my $CFG_THREAD_ID_ALLOW_BOLD      = 0;
my $CFG_THREAD_ID_ALLOW_ITALIC    = 0;
my $CFG_THREAD_ID_ALLOW_UNDERLINE = 0;
my $CFG_SHORTEN_LEN               = 5;
my $CFG_THREAD_ID_MIN             = 0;
my $CFG_HIDE_PREFIX               = 1;
my $CFG_MSGTHREADID_CACHE_SIZE    = 128;
my $CFG_NICK_CACHE_SIZE           = 16;
my $CFG_REPLIED_CACHE_SIZE        = 32;
my $CFG_ADD_NICK_REPLIED          = 1;
my $CFG_REPLY_AT_START            = 1;
my $CFG_REACTIONS_CACHE_SIZE      = 32;
my $CFG_SEND_TYPING               = 0;
my $CFG_TYPING_WINDOW_ACTIVITY    = 1;
my $CFG_LIVE_PREVIEW_HIDE_NICK    = 0;
my $CFG_COLORS_ANSI_24BIT         = 0;

my $REPLY_PREFIX_RE_STR = '';
my $RE_MSG_THREAD_AT;
my $RE_MSG_THREAD_3HEX;
my $RE_MSG_THREAD_3HEX_START;
my $RE_MSG_THREAD_3HEX_END;
my $RE_MSG_THREAD_3HEX_LEGACY_START = qr/^(?:\x03(\d{1,2}))?\[[0-9a-f]{3}->([0-9a-f]{3})\](?(1)(?:\x0f|\x03(?!\d))?)/;
my $RE_MSG_THREAD_3HEX_LEGACY_END   = qr/(?:\x03(\d{1,2}))?\[[0-9a-f]{3}->([0-9a-f]{3})\](?(1)(?:\x0f|\x03(?!\d))?)\s*$/;

sub reply_prefix_re {
    return $REPLY_PREFIX_RE_STR;
}

# Taken from nickcolor_expando irssi script and adapted for our use
sub xcolor_to_irssi {
    # Set to foreground xcolor
    my $c = "X".$_[0];
    my @ext_colour_off = (
    '.', '-', ',',
    '+', "'", '&',
    );
    if ($c =~ /^(X)(?:0([[:xdigit:]])|([1-6])(?:([0-9])|([a-z]))|7([a-x]))$/i) {
        my $bg = $1 eq 'x';
        my $col = defined $2 ? hex $2
            : defined $6 ? 232 + (ord lc $6) - (ord 'a')
            : 16 + 36 * ($3 - 1) + (defined $4 ? $4 : 10 + (ord lc $5) - (ord 'a'));
        if ($col < 0x10) {
            my $chr = chr $col + ord '0';
            return "\cD" . ($bg ? "/$chr" : "$chr/");
        }
        else {
            return "\cD" . $ext_colour_off[($col - 0x10) / 0x50 + $bg * 3] . chr (($col - 0x10) % 0x50 - 1 + ord '0');
        }
    } else {
        return $c;
    }
}

# Taken from hexcolors irssi script (_convert) and adapted for our use
# https://github.com/irssi/irssi/issues/1508
# https://modern.ircdocs.horse/formatting#hex-color
sub hex_to_ansi {
    return $_[0] if index($_[0], "\x04") == -1;

    my $text = $_[0];
    $text =~ s{
        \x04 ([0-9A-Fa-f]{2}) ([0-9A-Fa-f]{2}) ([0-9A-Fa-f]{2})
        ( ,  ([0-9A-Fa-f]{2}) ([0-9A-Fa-f]{2}) ([0-9A-Fa-f]{2}) )?
    }{
        (sprintf "\x1b[38;2;%d;%d;%dm",
         (hex $1), (hex $2), (hex $3)) . ( $4 ?
        (sprintf "\x1b[48;2;%d;%d;%dm",
         (hex $5), (hex $6), (hex $7)) : '' )
    }gex;

    $text =~ s{\x04}{\x1b[39m\x1b[49m}g if index($text, "\x04") != -1;

    return $text;
}

# Convert modern IRC strikethrough (0x1e) to ANSI escape sequences
# https://modern.ircdocs.horse/formatting.html#strikethrough
sub strikethrough_to_ansi {
    return $_[0] if index($_[0], "\x1e") == -1;

    my $text = $_[0];
    my $toggle = 0;

    # Replace each \x1e with the appropriate ANSI code based on the toggle state
    $text =~ s{\x1e}{
        $toggle ^= 1; # Flip the state between 1 and 0
        $toggle ? "\x1b[9m~" : "~\x1b[29m"
    }gex;

    # If the user left the strikethrough open at the end of the message, close it
    $text .= "\x1b[29m" if $toggle;

    return $text;
}

# Precomputed byte-to-weight table (0-9 => 0..9, a-z/A-Z => 10..35, all * 36)
# and color slot lookup tables rebuilt only when color settings change.
my @CHAR_VAL = (0) x 256;
for my $i (0 .. 9) {
    $CHAR_VAL[ord('0') + $i] = $i * 36;
}
for my $i (0 .. 25) {
    $CHAR_VAL[ord('a') + $i] = ($i + 10) * 36;
    $CHAR_VAL[ord('A') + $i] = ($i + 10) * 36;
}

my @THREAD_COLOR_RAW;
my @THREAD_COLOR_IRSSI;
my @THREAD_COLOR_FMT;
my $THREAD_COLOR_SLOTS = 0;

sub rebuild_thread_color_tables {
    # Fall back to all colors if selected list is empty (e.g. a fixed color is
    # set, or every color was filtered out by the config), otherwise modulus
    # dies and irssi unloads the script.
    my $colors = @thread_id_selected_colors ? \@thread_id_selected_colors : \@all_colors;
    my $color_count = @$colors;

    my @prepends = ('');
    my @fmt_mods = ('');
    if ($CFG_THREAD_ID_ALLOW_BOLD)      { push @prepends, "\x02"; push @fmt_mods, '%_'; }
    if ($CFG_THREAD_ID_ALLOW_ITALIC)    { push @prepends, "\x1d"; push @fmt_mods, '%I'; }
    if ($CFG_THREAD_ID_ALLOW_UNDERLINE) { push @prepends, "\x1f"; push @fmt_mods, '%U'; }

    my @irssi_codes = map {
        my $c = xcolor_to_irssi($_);
        ($c =~ /^\cD/ ? '' : "\x03") . $c;
    } @$colors;

    @THREAD_COLOR_RAW   = ();
    @THREAD_COLOR_IRSSI = ();
    @THREAD_COLOR_FMT   = ();

    for my $cls (0 .. $#prepends) {
        my $pre = $prepends[$cls];
        my $mod = $fmt_mods[$cls];
        for my $i (0 .. $color_count - 1) {
            my $idx = $i - 1;
            my $col = $colors->[$idx];
            push @THREAD_COLOR_RAW,   [$col, $pre];
            push @THREAD_COLOR_IRSSI, $pre . $irssi_codes[$idx];
            push @THREAD_COLOR_FMT,   "${mod}%X${col}";
        }
    }
    $THREAD_COLOR_SLOTS = scalar @THREAD_COLOR_IRSSI;
}

sub _thread_color_slot {
    my $n = 0;
    $n += $CHAR_VAL[$_] for unpack('C0C*', $_[0]);
    return $n % $THREAD_COLOR_SLOTS;
}

sub get_thread_format {
    return @{$THREAD_COLOR_RAW[_thread_color_slot($_[0])]};
}

sub thread_color {
    return $THREAD_COLOR_IRSSI[_thread_color_slot($_[0])];
}

sub mirc_color_to_format {
    my ($num) = @_;
    return '' unless defined $num && $num =~ /^\d{1,2}\z/;
    $num = int($num);
    return '' if $num < 0 || $num > 98;
    return $MIRC16_TO_FORMAT[$num] if $num < 16;
    if ($CFG_COLORS_ANSI_24BIT) {
        return '%Z' . $MIRC_EXT_HEX[$num - 16];
    }
    return '%X' . $MIRC_EXT_XCOLOR[$num - 16];
}

sub normalize_mirc_color {
    my ($num) = @_;
    return undef unless defined $num && $num =~ /^\d{1,2}\z/;
    $num = int($num);
    return undef if $num < 0 || $num > 98;
    return sprintf('%02d', $num);
}

sub get_server_thread_color {
    my ($id, $channel) = @_;
    return undef unless defined $id && $id ne '' && %MSGTHREADID_SERVER_COLOR;
    if (defined $channel && exists $MSGTHREADID_SERVER_COLOR{$channel}) {
        my $ch_colors = $MSGTHREADID_SERVER_COLOR{$channel};
        return $ch_colors->{$id} if defined $ch_colors->{$id};
        # Match a unique prefix/superstring when user typed a shorter or longer prefix than cached.
        my $found;
        for my $k (keys %$ch_colors) {
            next unless defined $ch_colors->{$k};
            if (rindex($k, $id, 0) == 0 || rindex($id, $k, 0) == 0) {
                return undef if defined $found;
                $found = $ch_colors->{$k};
            }
        }
        return $found if defined $found;
    }
    if ($id !~ /^[0-9a-f]{3}\z/) {
        for my $ch (keys %MSGTHREADID_SERVER_COLOR) {
            next if defined $channel && $ch eq $channel;
            return $MSGTHREADID_SERVER_COLOR{$ch}{$id}
                if defined $MSGTHREADID_SERVER_COLOR{$ch}{$id};
        }
    }
    return undef;
}

sub resolve_thread_color {
    my ($id, $channel, $srv_color) = @_;
    if (!$CFG_THREAD_ID_COLORS) {
        my $c = normalize_mirc_color($srv_color);
        $c = get_server_thread_color($id, $channel) unless defined $c;
        return defined($c) ? "\x03${c}" : '';
    }
    if ($CFG_THREAD_ID_COLOR != -1) {
        return $CFG_FIXED_COLOR_IRC;
    }
    return thread_color($id);
}

# Canonical, server-shortened, and partial thread/message ID patterns across
# supported bridges: Matrix (43-char v3/v4 or v1/v2 opaque:server, with or
# without leading '$', plus transparent short prefixes),
# Slack (34-80 char), Mattermost (26-char), Rocket.Chat (17-char),
# MSTeams (16-char), Google Chat (11-char), Signal/WhatsApp, and legacy 3-hex.
my $MATRIX_V1_ID_RE = qr/\$?[0-9A-Za-z\-_\.\+\/]++:(?:\[[0-9A-Fa-f:.]{2,45}\]|[0-9A-Za-z.-]++)(?::[0-9]{1,5})?/;
my $THREAD_ID_CANONICAL_RE = qr/[0-9a-z]{26}|\$?[0-9A-Za-z\-_\.\+\/]{43}|[0-9a-v]{34,80}|[0-9A-Za-z]{17}|[0-9a-v]{16}|[0-9A-Za-z_-]{11}|$MATRIX_V1_ID_RE/;
my $THREAD_ID_CANONICAL_FULL_RE = qr/^(?:$THREAD_ID_CANONICAL_RE)\z/;
my $THREAD_ID_CANONICAL_OR_3HEX_RE = qr/^(?:$THREAD_ID_CANONICAL_RE|[0-9a-f]{3})\z/;
my $THREAD_ID_RE = qr/(?:\$?[0-9A-Za-z\-_\.\+\/]{2,80}+(?![0-9A-Za-z\-_\.\+\/:])|$MATRIX_V1_ID_RE|\$?[0-9A-Za-z\-_\.\+\/]{2,80}+)(?:…)?(?![0-9A-Za-z\-_\.\+\/]|…)/;
my $THREAD_ID_FULL_RE = qr/^(?:$THREAD_ID_RE)\z/;
my $THREAD_ID_ANY_RE = qr/$THREAD_ID_RE|[0-9a-f]{3}/;
my $THREAD_ID_ANY_FULL_RE = qr/^(?:$THREAD_ID_ANY_RE)\z/;
my $THREAD_ID_PARTIAL_RE = qr/(?:$MATRIX_V1_ID_RE|\$[0-9A-Za-z\-_\.\+\/]{1,43}|[0-9a-v]{44,80}|[0-9A-Za-z\-_\.\+\/]{1,43})(?:…)?/;
my %MSGTHREADID_SERVER_SHORT;

sub rebuild_reply_prefix_regexes {
    my $override = $CFG_OVERRIDE_REPLY_PREFIX;
    my @prefixes = ('->', '↪');
    if (defined($override) && $override ne '' && $override ne '->' && $override ne '↪') {
        unshift(@prefixes, $override);
    }
    my $rp_re = join('|', map { quotemeta($_) } @prefixes);
    return if defined($RE_MSG_THREAD_AT) && $rp_re eq $REPLY_PREFIX_RE_STR;

    $REPLY_PREFIX_RE_STR      = $rp_re;
    $RE_MSG_THREAD_AT         = qr/(?:\x03(\d{1,2}))?\[($rp_re|[^\]\s\@,\x03]+)?\@\@($THREAD_ID_RE)(?:,(?:\x03(\d{1,2}))?\@\@($THREAD_ID_RE)(?(4)(?:\x03(?:\d{1,2})?)?))?\](?(1)(?:\x0f|\x03(?!\d))?)/;
    $RE_MSG_THREAD_3HEX       = qr/(?:\x03(\d{1,2}))?\[($rp_re)?([0-9a-f]{3})(?:,(?:\x03(\d{1,2}))?([0-9a-f]{3})(?(4)(?:\x03(?:\d{1,2})?)?))?\](?(1)(?:\x0f|\x03(?!\d))?)/;
    $RE_MSG_THREAD_3HEX_START = qr/^(?:\x03(\d{1,2}))?\[(?:$rp_re)?([0-9a-f]{3})\](?(1)(?:\x0f|\x03(?!\d))?)/;
    $RE_MSG_THREAD_3HEX_END   = qr/(?:\x03(\d{1,2}))?\[(?:$rp_re)?([0-9a-f]{3})\](?(1)(?:\x0f|\x03(?!\d))?)\s*$/;
}

sub is_server_short_id {
    my ($target, $id) = @_;
    return 0 unless defined $id && length($id);
    return 1 if defined $target && $MSGTHREADID_SERVER_SHORT{$target} && $MSGTHREADID_SERVER_SHORT{$target}{$id};
    return 0 if $id =~ $THREAD_ID_CANONICAL_OR_3HEX_RE;
    return 1;
}
# Quote-in-reply prefix: '>' with optional length modifier (e.g. >5l, >6w, >10c).
my $QUOTE_MOD_RE = qr/[1-9][0-9]*[lLwWcC]/;
my $QUOTE_PREFIX_RE = qr/>(?:$QUOTE_MOD_RE)?/;
my $HISTORY_ID_RE = qr/!!|!\$/;
my $INPUT_PREFIX_RE = qr/(?:$QUOTE_PREFIX_RE\@\@(?:$THREAD_ID_PARTIAL_RE|$HISTORY_ID_RE)|\@\@(?:$THREAD_ID_PARTIAL_RE|$HISTORY_ID_RE)(?:\s+$QUOTE_PREFIX_RE(?:\@(?=\s|$)|\@\@(?:$THREAD_ID_PARTIAL_RE|$HISTORY_ID_RE)))?)/;

sub thread_id_prefix_offset {
    my ($id) = @_;
    return substr($id, 0, 1) eq '$' ? 1 : 0;
}

sub shorten_thread_id {
    my ($id, $len) = @_;
    return $id unless defined $id && $len > 0 && $len < 25 && $id !~ /^[0-9a-f]{3}$/ && $id !~ /…$/;
    my $offset = thread_id_prefix_offset($id);
    return $id unless length($id) > $len + $offset;
    return substr($id, 0, $len + $offset) . '…';
}

sub cmd_matterircd_complete_thread_id_get_color {
    my ($data, $server, $wi) = @_;
    my $id = $data // '';
    $id =~ s/^\s+|\s+$//g;
    $id =~ s/^\[?(?:$QUOTE_PREFIX_RE|[↪\->]*)(?:\@\@?)?//;
    $id =~ s/(?:…|\.\.\.|\])+$//;

    return unless length($id);

    if ($wi && ($wi->{type} eq 'CHANNEL' || $wi->{type} eq 'QUERY')) {
        my ($full_id, $match_count) = msgthreadid_find($wi->{name}, $id);
        if (!$full_id && $id =~ $THREAD_ID_ANY_FULL_RE) {
            $full_id = $id;
            $match_count = 1;
        }
        if (!$full_id || $match_count != 1) {
            _wi_print($wi, "[matterircd_complete] No unique full message/thread ID found for ${id}");
            return;
        }
        $id = $full_id;
    }

    my $channel = ($wi && ($wi->{type} eq 'CHANNEL' || $wi->{type} eq 'QUERY')) ? $wi->{name} : undef;

    if (!$CFG_THREAD_ID_COLORS) {
        my $srv_color = get_server_thread_color($id, $channel);
        if (defined $srv_color) {
            _wi_print($wi, "Server thread color for \x03${srv_color}${id}\x03 is IRC color ${srv_color}");
        } else {
            _wi_print($wi, "Internal thread colors are disabled and no server color is cached for ${id}");
        }
        return;
    }

    my ($color, $prepend) = get_thread_format($id);
    my $n = xcolor_to_irssi($color);
    _wi_print($wi, "Thread color for $prepend" . ($n =~ /^\cD/ ? "" : "\x03") . "$n${id}\x0f is $color");
}
Irssi::command_bind('matterircd_complete_thread_id_get_color', 'cmd_matterircd_complete_thread_id_get_color');

# Parsed matterircd_complete_networks, only re-split when the setting changes
# rather than on every message/keypress/completion.
my $CHATNETS_RAW;
my %CHATNETS;
my $CHATNETS_ALL = 0;
my %CHATNET_BY_TAG;

sub chatnet_enabled {
    my ($server_or_chatnet) = @_;

    return 0 unless defined $server_or_chatnet;

    if (!defined($CHATNETS_RAW)) {
        $CHATNETS_RAW = Irssi::settings_get_str('matterircd_complete_networks');
        %CHATNETS = map { lc($_) => 1 } split(' ', $CHATNETS_RAW);
        $CHATNETS_ALL = exists $CHATNETS{'*'} ? 1 : 0;
        %CHATNET_BY_TAG = ();
    }
    return 1 if $CHATNETS_ALL;
    return 0 unless %CHATNETS;

    if (ref($server_or_chatnet)) {
        my $tag = $server_or_chatnet->{tag};
        if (defined $tag && $tag ne '') {
            return $CHATNET_BY_TAG{$tag} if exists $CHATNET_BY_TAG{$tag};
            my $cn = $server_or_chatnet->{chatnet};
            my $enabled = (defined $cn && exists $CHATNETS{lc($cn)})
                       || exists $CHATNETS{lc($tag)} ? 1 : 0;
            $CHATNET_BY_TAG{$tag} = $enabled;
            return $enabled;
        }
        my $cn = $server_or_chatnet->{chatnet};
        return (defined $cn && exists $CHATNETS{lc($cn)}) ? 1 : 0;
    }

    return exists $CHATNETS{lc($server_or_chatnet)};
}

my $NICK_IGNORE_RAW;
my %NICK_IGNORE;
sub nick_ignored {
    my ($nick) = @_;

    return 0 unless defined $nick;

    if (!defined($NICK_IGNORE_RAW)) {
        $NICK_IGNORE_RAW = Irssi::settings_get_str('matterircd_complete_nick_ignore');
        %NICK_IGNORE = map { $_ => 1 } split(' ', $NICK_IGNORE_RAW);
    }
    return 0 unless %NICK_IGNORE;
    return exists $NICK_IGNORE{$nick};
}

my $CHANNEL_DONT_IGNORE_RAW;
my %CHANNEL_DONT_IGNORE;
sub channel_dont_ignore {
    my ($target) = @_;

    return 0 unless defined $target;

    if (!defined($CHANNEL_DONT_IGNORE_RAW)) {
        $CHANNEL_DONT_IGNORE_RAW = Irssi::settings_get_str('matterircd_complete_channel_dont_ignore');
        %CHANNEL_DONT_IGNORE = map { lc($_) => 1 } split(' ', $CHANNEL_DONT_IGNORE_RAW);
    }
    return 0 unless %CHANNEL_DONT_IGNORE;
    return exists $CHANNEL_DONT_IGNORE{lc($target)};
}

my %SERVICE_NICKS = map { $_ => 1 } qw(mattermost matrix slack msteams googlechat rocketchat signal whatsapp);

sub update_msgthreadid {
    my($server, $msg, $nick, $address, $target) = @_;

    return unless chatnet_enabled($server);

    # Only signal_continue() for messages we changed. Every call leaks a
    # little memory in irssi's perl bindings and most messages are untouched.
    my $changed = 0;

    # Replace tabs with spaces.
    # https://github.com/irssi/irssi/issues/1499
    if (index($msg, "\t") != -1) {
        $msg =~ s/\t/        /g;
        $changed = 1;
    }

    # Work around irssi's lack of support for modern IRC hex colors
    # https://github.com/irssi/irssi/issues/1508
    if (index($msg, "\x04") != -1) {
        $msg = hex_to_ansi($msg);
        $changed = 1;
    }

    # Work around irssi's lack of support for modern IRC strikethrough
    # https://github.com/irssi/irssi/issues/1589
    if (index($msg, "\x1e") != -1) {
        $msg = strikethrough_to_ansi($msg);
        $changed = 1;
    }

    if (index($msg, '[') == -1) {
        Irssi::signal_continue($server, $msg, $nick, $address, $target) if $changed;
        return;
    }

    my $prefix = '';
    my $msgthreadid = '';
    my $msgpostid = '';
    my $srv_thread_color;
    my $srv_post_color;
    my $reply_prefix = $CFG_OVERRIDE_REPLY_PREFIX;
    my $thread_m_style = 0;
    my ($match_start, $match_len);

    if (index($msg, '@@') != -1 && $msg =~ $RE_MSG_THREAD_AT) {
        $match_start = $-[0];
        $match_len = $+[0] - $-[0];
        $srv_thread_color = $1;
        $prefix = (defined($reply_prefix) && $reply_prefix ne '') ? $reply_prefix : $2 if defined($2) && $2 ne '';
        $msgthreadid = $3;
        $srv_post_color = $4;
        $msgpostid = defined($5) ? $5 : '';
    } elsif ($msg =~ $RE_MSG_THREAD_3HEX) {
        $match_start = $-[0];
        $match_len = $+[0] - $-[0];
        $srv_thread_color = $1;
        $prefix = (defined($reply_prefix) && $reply_prefix ne '') ? $reply_prefix : $2 if defined($2) && $2 ne '';
        $msgthreadid = $3;
        $srv_post_color = $4;
        $msgpostid = defined($5) ? $5 : '';
        $thread_m_style = 1;
    }
    if (not $msgthreadid) {
        Irssi::signal_continue($server, $msg, $nick, $address, $target) if $changed;
        return;
    }

    my $channel_key = (defined($target) && (substr($target, 0, 1) eq '#' || $nick eq $server->{nick})) ? $target : $nick;
    (my $thread_color_key = $msgthreadid) =~ s/…\z//;
    my $thread_color = resolve_thread_color($thread_color_key, $channel_key, $srv_thread_color);
    my $post_color = '';
    if ($msgpostid ne '') {
        (my $post_color_key = $msgpostid) =~ s/…\z//;
        my $eff_srv_post_color = defined($srv_post_color) ? $srv_post_color : $srv_thread_color;
        $post_color = resolve_thread_color($post_color_key, $channel_key, $eff_srv_post_color);
        $post_color = '' if $post_color eq $thread_color;
    }

    # Show that message is reply to a thread. (backwards compatibility
    # when matterircd doesn't show reply)
    if ((not $prefix) && index($msg, '(re @') != -1 && ($msg =~ /\(re \@.*\)/)) {
        $prefix = $reply_prefix;
    }

    if (not $CFG_HIDE_PREFIX) {
        $prefix = "${prefix}\@\@";
    }

    my $len = $CFG_SHORTEN_LEN;
    if (($len > 0) && ($len < 25) && (!$SERVICE_NICKS{$nick}) && ($thread_m_style != 1)) {
        # Shorten to length configured. We use unicode ellipsis (...)
        # here to both allow word selection to just select parts of
        # the message/thread ID when copying & pasting and save on
        # screen real estate.
        $msgthreadid = shorten_thread_id($msgthreadid, $len);
        $msgpostid   = shorten_thread_id($msgpostid, $len) if $msgpostid ne '';
    }

    my $reset_code = $CFG_THREAD_ID_COLORS ? "\x0f" : "\x03";
    my $color_end = ($thread_color ne '') ? $reset_code : '';

    my $replacement;
    if ($msgpostid eq '') {
        $replacement = "${thread_color}[${prefix}${msgthreadid}]${color_end}";
    } elsif ($post_color ne '') {
        my $restore_color = ($thread_color ne '') ? $thread_color : $reset_code;
        $replacement = "${thread_color}[${prefix}${msgthreadid},${post_color}${msgpostid}${restore_color}]${color_end}";
    } else {
        $replacement = "${thread_color}[${prefix}${msgthreadid},${msgpostid}]${color_end}";
    }

    if (substr($msg, $match_start, $match_len) ne $replacement) {
        substr($msg, $match_start, $match_len, $replacement);
        $changed = 1;
    }

    Irssi::signal_continue($server, $msg, $nick, $address, $target) if $changed;
}
Irssi::signal_add_last('message irc action', 'update_msgthreadid');
Irssi::signal_add_last('message irc notice', 'update_msgthreadid');
Irssi::signal_add_last('message private', 'update_msgthreadid');
Irssi::signal_add_last('message public', 'update_msgthreadid');

sub cache_store {
    my ($cache_ref, $item, $cache_size) = @_;

    return 0 unless $item ne '';

    if (defined($cache_ref->[0]) && ($cache_ref->[0] eq $item)) {
        return 0;
    }

    # Insert item in cache early to ensure there isn't a read then
    # update/modify race where the item doesn't currently exist in the
    # cache.
    unshift(@$cache_ref, $item);

    # We want to reduce duplicates by removing them currently in the
    # per-channel cache. But as a trade off in favor of
    # speed/performance, rather than traverse the entire per-channel
    # cache, we cap/limit it.
    my $limit = 16;
    my $max = ($#$cache_ref < $limit)? $#$cache_ref : $limit;
    for my $i (1 .. $max) {
        if (defined($cache_ref->[$i]) && ($cache_ref->[$i] eq $item)) {
            splice(@$cache_ref, $i, 1);
            last;
        }
    }

    if (($cache_size > 0) && (scalar(@$cache_ref) > $cache_size)) {
        splice(@$cache_ref, $cache_size);
    }

    return 1;
}


#==============================================================================

# Adds tab-complete or keybinding insertion of messages/threads
# seen. This makes it easier for replying directly to threads in
# Mattermost or creating new threads.


Irssi::settings_add_int('matterircd_complete', 'matterircd_complete_message_thread_id_cache_size', 128);

my $CACHE_DIRTY = 0;
my $last_preview_key;

my %MSGTHREADID_CACHE;
my %MSGTHREADID_LAST_NICK;
# Cache for most recent threads and posts for more accurate auto completion
my %MSGTHREADID_MOST_RECENT_CACHE;
# Last message's thread/post IDs per channel for permalink generation
my %LAST_CHANNEL_MSGTHREAD;

sub cmd_matterircd_complete_msgthreadid_cache_dump {
    my ($data, $server, $wi) = @_;

    return unless chatnet_enabled($server);
    if (not $data) {
        return unless ref $wi and ($wi->{type} eq 'CHANNEL' or $wi->{type} eq 'QUERY');
    }

    my $channel = $data ? $data : $wi->{name};
    # Remove leading and trailing whitespace.
    $channel =~ tr/ \t//d;

    _wi_print($wi, "${channel}: Message/Thread ID cache");

    if ((not exists($MSGTHREADID_CACHE{$channel})) || (scalar @{$MSGTHREADID_CACHE{$channel}} == 0)) {
        _wi_print($wi, "${channel}: Empty");
        return;
    }

    foreach my $msgthread_id (@{$MSGTHREADID_CACHE{$channel}}) {
        my $nick = $MSGTHREADID_LAST_NICK{$channel}{$msgthread_id};
        my $nick_str = (defined $nick && length $nick) ? " (\@${nick})" : "";
        my $color = resolve_thread_color($msgthread_id, $channel);
        my $color_end = ($color ne '') ? "\x0f" : "";
        _wi_print($wi, "${channel}: ${color}${msgthread_id}${color_end}${nick_str}");
    }

    _wi_print($wi, "${channel}: Total: " . scalar @{$MSGTHREADID_CACHE{$channel}});
}
Irssi::command_bind('matterircd_complete_msgthreadid_cache_dump', 'cmd_matterircd_complete_msgthreadid_cache_dump');

sub cmd_matterircd_complete_msgthreadid_most_recent_cache_dump {
    my ($data, $server, $wi) = @_;

    return unless chatnet_enabled($server);
    if (not $data) {
        return unless ref $wi and ($wi->{type} eq 'CHANNEL' or $wi->{type} eq 'QUERY');
    }

    my $channel = $data ? $data : $wi->{name};
    # Remove leading and trailing whitespace.
    $channel =~ tr/ \t//d;

    _wi_print($wi, "${channel}: Most recent Message/Thread ID cache");

    if ((not exists($MSGTHREADID_MOST_RECENT_CACHE{$channel})) || (scalar @{$MSGTHREADID_MOST_RECENT_CACHE{$channel}} == 0)) {
        _wi_print($wi, "${channel}: Empty");
        return;
    }

    foreach my $msgthread_id (@{$MSGTHREADID_MOST_RECENT_CACHE{$channel}}) {
        my $nick = $MSGTHREADID_LAST_NICK{$channel}{$msgthread_id};
        my $nick_str = (defined $nick && length $nick) ? " (\@${nick})" : "";
        my $color = resolve_thread_color($msgthread_id, $channel);
        my $color_end = ($color ne '') ? "\x0f" : "";
        _wi_print($wi, "${channel}: ${color}${msgthread_id}${color_end}${nick_str}");
    }

    _wi_print($wi, "${channel}: Total: " . scalar @{$MSGTHREADID_MOST_RECENT_CACHE{$channel}});
}
Irssi::command_bind('matterircd_complete_msgthreadid_most_recent_cache_dump', 'cmd_matterircd_complete_msgthreadid_most_recent_cache_dump');

sub cmd_last_message_permalink {
    my ($data, $server, $wi) = @_;

    return unless chatnet_enabled($server);
    return unless ref $wi and ($wi->{type} eq 'CHANNEL' or $wi->{type} eq 'QUERY');

    my $channel = $wi->{name};
    my $base_url = Irssi::settings_get_str('matterircd_complete_permalink_base_url');

    # Check for short or full ID in command arguments or active input prompt
    my $input = Irssi::parse_special('$L');
    my $target_id;
    if (defined $data && $data =~ /^\s*(?:(?:$QUOTE_PREFIX_RE)?\@\@)?($THREAD_ID_PARTIAL_RE)\s*$/) {
        $target_id = $1;
    } elsif ($input =~ /^(?:$QUOTE_PREFIX_RE)?@@($THREAD_ID_PARTIAL_RE)(?:\s|$)/) {
        $target_id = $1;
    }

    if (defined $target_id && length $target_id) {
        $target_id =~ s/…$//;
        my ($full_id, $match_count) = msgthreadid_find($channel, $target_id);
        if (!$full_id && $target_id =~ $THREAD_ID_FULL_RE) {
            $full_id = $target_id;
            $match_count = 1;
        }
        if (!$full_id || $match_count != 1) {
            _wi_print($wi, "[matterircd_complete] No unique full message/thread ID found for ${target_id}");
            return;
        }
        if (is_server_short_id($channel, $full_id)) {
            my $service_nick = Irssi::settings_get_str('matterircd_complete_service_account_nick');
            $server->command("MSG ${service_nick} PERMALINK ${channel} ${full_id}");
            return;
        }
        _wi_print($wi, "Thread ID: ${base_url}${full_id}");
        return;
    }

    if (!exists($LAST_CHANNEL_MSGTHREAD{$channel})) {
        _wi_print($wi, "[matterircd_complete] No message/thread ID cached for ${channel}");
        return;
    }

    my $thread_id = $LAST_CHANNEL_MSGTHREAD{$channel}{thread_id};
    my $post_id   = $LAST_CHANNEL_MSGTHREAD{$channel}{post_id};

    if (is_server_short_id($channel, $thread_id) || ($post_id ne '' && is_server_short_id($channel, $post_id))) {
        my $service_nick = Irssi::settings_get_str('matterircd_complete_service_account_nick');
        my $req_id = ($post_id ne '') ? $post_id : $thread_id;
        $server->command("MSG ${service_nick} PERMALINK ${channel} ${req_id}");
        return;
    }

    _wi_print($wi, "Thread ID: ${base_url}${thread_id}");
    if ($post_id ne '') {
        _wi_print($wi, "Message ID: ${base_url}${post_id}");
    }
}
Irssi::command_bind('matterircd_complete_last_message_permalink', 'cmd_last_message_permalink');

Irssi::settings_add_int('matterircd_complete', 'matterircd_complete_scrollback_lines', 5);
Irssi::settings_add_str('matterircd_complete', 'matterircd_complete_service_account_nick', 'mattermost');

sub cmd_matterircd_complete_scrollback {
    my ($data, $server, $wi) = @_;

    return unless chatnet_enabled($server);
    return unless ref $wi and ($wi->{type} eq 'CHANNEL' or $wi->{type} eq 'QUERY');

    my $channel = $wi->{name};
    my $lines = ($data && $data =~ /^\s*(\d+)\s*$/) ? $1
              : Irssi::settings_get_int('matterircd_complete_scrollback_lines');
    my $service_nick = Irssi::settings_get_str('matterircd_complete_service_account_nick');

    $server->command("msg ${service_nick} scrollback ${channel} ${lines}");
}
Irssi::command_bind('matterircd_complete_scrollback', 'cmd_matterircd_complete_scrollback');

Irssi::settings_add_int('matterircd_complete', 'matterircd_complete_message_thread_id_recent_timeout', 45);

my $MSGTHREADID_CACHE_SEARCH_ENABLED = 0;
my $MSGTHREADID_CACHE_SEARCH_TARGET = '';
my %MSGTHREADID_CACHE_SEARCH_RECENT;
my %MSGTHREADID_CACHE_SEARCH_RECENT_TIME;
my @MSGTHREADID_CACHE_COMBINED;
my $MSGTHREADID_CACHE_INDEX = 0;
sub cmd_message_thread_id_search {
    my ($data, $server, $wi) = @_;

    return unless chatnet_enabled($server);
    return unless $CFG_MSGTHREADID_CACHE_SIZE;
    return unless ref $wi and ($wi->{type} eq 'CHANNEL' or $wi->{type} eq 'QUERY');
    return unless exists($MSGTHREADID_CACHE{$wi->{name}});

    # Use frozen snapshot on the first cmd_message_thread_id_search call.
    if (!$MSGTHREADID_CACHE_SEARCH_ENABLED || $MSGTHREADID_CACHE_SEARCH_TARGET ne $wi->{name}) {
        @MSGTHREADID_CACHE_COMBINED = @{$MSGTHREADID_CACHE{$wi->{name}}};

        # Prioritize the thread we replied to if within the expiration timeout.
        my $recent_id = $MSGTHREADID_CACHE_SEARCH_RECENT{$wi->{name}};
        my $recent_time = $MSGTHREADID_CACHE_SEARCH_RECENT_TIME{$wi->{name}} // 0;
        my $timeout = Irssi::settings_get_int('matterircd_complete_message_thread_id_recent_timeout');

        if (defined $recent_id && length $recent_id && (time() - $recent_time < $timeout)) {
            if (!@MSGTHREADID_CACHE_COMBINED || $MSGTHREADID_CACHE_COMBINED[0] ne $recent_id) {
                # Deduplicate and place at the beginning
                @MSGTHREADID_CACHE_COMBINED = grep { $_ ne $recent_id } @MSGTHREADID_CACHE_COMBINED;
                unshift(@MSGTHREADID_CACHE_COMBINED, $recent_id);
            }
        }

        return unless scalar @MSGTHREADID_CACHE_COMBINED;

        $MSGTHREADID_CACHE_SEARCH_ENABLED = 1;
        $MSGTHREADID_CACHE_SEARCH_TARGET = $wi->{name};
        $MSGTHREADID_CACHE_INDEX = 0;
    }

    return unless scalar @MSGTHREADID_CACHE_COMBINED;

    if ($MSGTHREADID_CACHE_INDEX > $#MSGTHREADID_CACHE_COMBINED) {
        $MSGTHREADID_CACHE_INDEX = 0;
    }

    my $msgthreadid = $MSGTHREADID_CACHE_COMBINED[$MSGTHREADID_CACHE_INDEX];
    $MSGTHREADID_CACHE_INDEX += 1;
    if ($MSGTHREADID_CACHE_INDEX > $#MSGTHREADID_CACHE_COMBINED) {
        # Cycle back to the start.
        $MSGTHREADID_CACHE_INDEX = 0;
    }

    if ($msgthreadid) {
        my $len = $CFG_THREAD_ID_MIN || $CFG_SHORTEN_LEN;

        my $thread_m_style = ($msgthreadid =~ /^[0-9a-f]{3}\z/) ? 1 : 0;
        my $insert_id = $msgthreadid;

        if (($len > 0) && ($len < 25) && ($thread_m_style != 1)) {
            my $full_len = length($msgthreadid);
            my $target = $wi->{name};
            my $main_list   = $MSGTHREADID_CACHE{$target};
            my $recent_list = $MSGTHREADID_MOST_RECENT_CACHE{$target};

            my $offset = thread_id_prefix_offset($msgthreadid);
            my $cur_len = $len + $offset;

            # Expand beyond $cur_len if another cached thread shares the same prefix
            while ($cur_len < $full_len) {
                my $prefix = substr($msgthreadid, 0, $cur_len);
                my $collision = 0;
                for my $list ($main_list, $recent_list) {
                    next unless $list;
                    for my $other (@$list) {
                        next if $other eq $msgthreadid;
                        if (rindex($other, $prefix, 0) == 0) {
                            $collision = 1;
                            last;
                        }
                    }
                    last if $collision;
                }
                last unless $collision;
                $cur_len++;
            }

            $insert_id = substr($msgthreadid, 0, $cur_len);
        }

        # Save input text.
        my $input = Irssi::parse_special('$L');
        # Remove existing thread, preserving >[<N><l|w|c>]@@ quote prefix if present.
        my $quote = ($input =~ s/^($QUOTE_PREFIX_RE)?@@(?:$THREAD_ID_PARTIAL_RE)?\s*// && defined $1) ? $1 : '';
        # Insert message/thread ID from cache.
        Irssi::gui_input_set_pos(0);
        Irssi::gui_input_set("${quote}\@\@${insert_id} ${input}");
        queue_thread_preview();
    }
}
Irssi::command_bind('message_thread_id_search', 'cmd_message_thread_id_search');

sub cmd_message_thread_id_last {
    my ($data, $server, $wi) = @_;

    my $window = Irssi::active_win();
    return unless $window && $window->{active_server} && $window->{active};
    return unless chatnet_enabled($window->{active_server});

    my $target = $window->{active}->{name};
    my $input = Irssi::parse_special('$L');
    my $pos = Irssi::gui_input_get_pos();
    my $id;

    # Support argument passed directly: /message_thread_id_last [[>[<N><l|w|c>]]@@]<id>
    if (defined $data && $data =~ /^\s*(?:(?:$QUOTE_PREFIX_RE)?\@\@)?($THREAD_ID_PARTIAL_RE)\s*$/) {
        $id = $1;
    } elsif ($input =~ /^(?:$QUOTE_PREFIX_RE)?@@($THREAD_ID_PARTIAL_RE)(?:\s|$)/) {
        $id = $1;
    } elsif (exists $MSGTHREADID_CACHE{$target} && @{$MSGTHREADID_CACHE{$target}}) {
        # Fallback to latest thread if prompt is empty
        $id = $MSGTHREADID_CACHE_SEARCH_RECENT{$target}
           // $MSGTHREADID_CACHE{$target}[0];
    }

    return unless defined $id && length $id;

    # Irssi's /last (lastlog) searches the visible window scrollback text.
    # We must search for the shortened prefix that actually appears on screen.
    my $len = $CFG_SHORTEN_LEN;
    my $thread_m_style = ($id =~ /^[0-9a-f]{3}\z/) ? 1 : 0;
    my $search_id = $id;
    my $full_id = msgthreadid_find($target, $search_id);
    if ($full_id) {
        if (substr($full_id, 0, 1) eq '$' && substr($search_id, 0, 1) ne '$') {
            $search_id = "\$${search_id}";
        } elsif (substr($full_id, 0, 1) ne '$' && substr($search_id, 0, 1) eq '$') {
            $search_id = substr($search_id, 1);
        }
    }
    my $offset = thread_id_prefix_offset($search_id);
    if (($len > 0) && ($len < 25) && ($thread_m_style != 1) && (length($search_id) > $len + $offset)) {
        $search_id = substr($search_id, 0, $len + $offset);
    }

    # Escape reply prefix and ID so '$' in Matrix IDs doesn't act as EOL anchor
    my $rp_re      = reply_prefix_re();
    my $escaped_id = quotemeta($search_id);

    # Constrain both root thread IDs and post IDs to remain inside bracketed markers [...]
    $window->command("last -regexp \\[(?:(${rp_re}|[^\\]\\s\@,\\x03]+)?|[^\\\]]*?,)(\@\@)?${escaped_id}");
    Irssi::gui_input_set($input);
    Irssi::gui_input_set_pos($pos);
    queue_thread_preview();
}
Irssi::command_bind('message_thread_id_last', 'cmd_message_thread_id_last');

our $current_thread_preview = '';
our $current_thread_preview_full = '';

my $ESC_PRESSED = 0;
my $O_PRESSED   = 0;
sub signal_gui_key_pressed_msgthreadid {
    my ($key) = @_;

    # If search mode is not active, only intercept Ctrl+C when an @@ or >[<N><l|w|c>]@@ prefix is present
    if (! $MSGTHREADID_CACHE_SEARCH_ENABLED) {
        return unless $key == $KEY_CTRL_C;
        my $input = Irssi::parse_special('$L');
        return unless $input =~ /^(?:$QUOTE_PREFIX_RE)?@@/;
    }

    my $server = Irssi::active_server();
    return unless chatnet_enabled($server);

    if (($key == $KEY_RET) || ($key == $KEY_CTRL_U)) {
        $MSGTHREADID_CACHE_SEARCH_ENABLED = 0;
        @MSGTHREADID_CACHE_COMBINED = ();
        $MSGTHREADID_CACHE_INDEX = 0;

        $ESC_PRESSED = 0;
        $O_PRESSED = 0;
    }

    # Cancel/abort, so remove thread stuff.
    elsif ($key == $KEY_CTRL_C) {
        my $input = Irssi::parse_special('$L');

        # Remove the Ctrl+C character (ASCII 3).
        $input =~ s/\x03//g;

        my $pos = 0;
        if ($input =~ s/^((?:$QUOTE_PREFIX_RE\@\@(?:$THREAD_ID_PARTIAL_RE|$HISTORY_ID_RE)?|\@\@(?:$THREAD_ID_PARTIAL_RE|$HISTORY_ID_RE)?(?:\s+$QUOTE_PREFIX_RE(?:\@(?=\s|$)|\@\@(?:$THREAD_ID_PARTIAL_RE|$HISTORY_ID_RE)?))?)\s*)//) {
            $pos = Irssi::gui_input_get_pos() - length($1);
        }

        # We also want to move the input position back one for Ctrl+C char.
        $pos = $pos > 0 ? $pos - 1 : 0;

        # Replace the text in the input box with our modified version,
        # then move cursor position to where it was without the
        # message/thread ID.
        Irssi::gui_input_set($input);
        Irssi::gui_input_set_pos($pos);

        $MSGTHREADID_CACHE_SEARCH_ENABLED = 0;
        @MSGTHREADID_CACHE_COMBINED = ();
        $MSGTHREADID_CACHE_INDEX = 0;

        $ESC_PRESSED = 0;
        $O_PRESSED = 0;

        if ($current_thread_preview ne '' || $current_thread_preview_full ne '') {
            $last_preview_key = undef;
            $current_thread_preview = '';
            $current_thread_preview_full = '';
            Irssi::statusbar_items_redraw('matterircd_thread');
            Irssi::statusbar_items_redraw('matterircd_thread_full');
        }
    }

    # For 'down arrow', it's a sequence of ESC + O + B.
    elsif ($key == $KEY_ESC) {
        $ESC_PRESSED = 1;
    }
    elsif ($key == $KEY_O) {
        $O_PRESSED = 1;
    }
    elsif ($key == $KEY_B && $O_PRESSED && $ESC_PRESSED) {
        $MSGTHREADID_CACHE_SEARCH_ENABLED = 0;
        @MSGTHREADID_CACHE_COMBINED = ();
        $MSGTHREADID_CACHE_INDEX = 0;

        $ESC_PRESSED = 0;
        $O_PRESSED = 0;
    }
    # Reset sequence on any other keys pressed.
    elsif ($O_PRESSED || $ESC_PRESSED) {
        $ESC_PRESSED = 0;
        $O_PRESSED = 0;
    }
}
Irssi::signal_add_last('gui key pressed', 'signal_gui_key_pressed_msgthreadid');

sub signal_complete_word_msgthread_id {
    my ($complist, $window, $word, $linestart, $want_space) = @_;

    return unless chatnet_enabled($window->{active_server});
    return unless $CFG_MSGTHREADID_CACHE_SIZE;
    return if (substr($word, 0, 1) eq '@' and substr($word, 0, 2) ne '@@');
    return unless $window->{active} and ($window->{active}->{type} eq 'CHANNEL' || $window->{active}->{type} eq 'QUERY');

    my $target = $window->{active}->{name};
    # Allow explicit channel arguments in commands (e.g. /cmd #chan or /msg <bot> [subcmd] #chan)
    # while preserving the active window target for pure message commands (/say, /me, /action)
    if ($linestart && $linestart =~ /^\s*\/(?!say\b|me\b|action\b)(?:(?:msg|notice)\s+[^#\s]\S*\s+(?:\S+\s+)?|\S+\s+)(#[^\s,:]+)/i) {
        $target = $1;
    }
    return unless exists($MSGTHREADID_CACHE{$target});

    # Irssi trims trailing whitespace from $linestart, so check raw input before cursor.
    # Reject incomplete prefixes with whitespace (such as "@@ ytj" or "@@$ ytj") even
    # when the cursor is positioned mid-word.
    my $pos = Irssi::gui_input_get_pos();
    my $before_cursor = substr(Irssi::parse_special('$L'), 0, $pos);
    return if $before_cursor =~ /\@\@\$?\s+\S*$/;

    my $quote_prefix = '';
    my $has_at_prefix = 0;
    my $linestart_at_dollar = defined($linestart) && $linestart =~ /\@\@\$\z/ ? 1 : 0;
    my $linestart_at        = !$linestart_at_dollar && defined($linestart) && $linestart =~ /\@\@\z/ ? 1 : 0;

    if ($word =~ s/^($QUOTE_PREFIX_RE)\@\@//) {
        $quote_prefix = $1;
        $has_at_prefix = 1;
    } elsif (substr($word, 0, 2) eq '@@') {
        $word = substr($word, 2);
        $has_at_prefix = 1;
    } elsif ($linestart_at_dollar || $linestart_at) {
        $has_at_prefix = 1;
    }

    # Normalize search term by stripping leading '$' so typing either '@@ytj' or '@@$ytj' matches
    my $has_dollar = 0;
    if (substr($word, 0, 1) eq '$') {
        $word = substr($word, 1);
        $has_dollar = 1;
    } elsif ($linestart_at_dollar) {
        $has_dollar = 1;
    }

    return unless $has_at_prefix || $has_dollar;

    # Only shorten when replying at line start or quoting as the second word after @@<THREAD_ID>.
    # In commands (like /msg mattermost scrollback) or mid-line references, matterircd requires
    # the full canonical ID.
    my $is_reply = (!defined($linestart)
        || $linestart =~ /^\s*(?:(?:$QUOTE_PREFIX_RE)?\@\@\$?)?$/
        || ($quote_prefix ne '' && $linestart =~ /^\s*\@\@(?:$THREAD_ID_PARTIAL_RE|$HISTORY_ID_RE)$/)
        || $linestart =~ /^\s*\@\@(?:$THREAD_ID_PARTIAL_RE|$HISTORY_ID_RE)\s+$QUOTE_PREFIX_RE\@\@\$?$/);
    my $min_len = $is_reply ? ($CFG_THREAD_ID_MIN || $CFG_SHORTEN_LEN) : 0;

    my %seen;
    my @candidates;
    for my $list ($MSGTHREADID_MOST_RECENT_CACHE{$target}, $MSGTHREADID_CACHE{$target}) {
        next unless $list;
        for my $id (@$list) {
            push(@candidates, $id) unless $seen{$id}++;
        }
    }

    # Pre-bucket candidates by their base prefix length so collision checks are
    # O(1) for the common non-colliding case instead of O(N^2).
    my %prefix_buckets;
    my $do_shorten = ($min_len > 0 && $min_len < 25) ? 1 : 0;
    if ($do_shorten) {
        for my $id (@candidates) {
            my $base_len = $min_len + (substr($id, 0, 1) eq '$' ? 1 : 0);
            push(@{$prefix_buckets{substr($id, 0, $base_len)}}, $id);
        }
    }

    my $raw_word_len = length($word);
    foreach my $msgthread_id (@candidates) {
        my $is_matrix = (substr($msgthread_id, 0, 1) eq '$') ? 1 : 0;
        # Preserve Matrix ID filtering when the user explicitly typed '$'
        next if $has_dollar && !$is_matrix;

        # Match against the ID ignoring any leading '$'
        if ($raw_word_len) {
            my $matched = $is_matrix
                ? (rindex($msgthread_id, $word, 1) == 1)
                : (rindex($msgthread_id, $word, 0) == 0);
            next unless $matched;
        }

        my $insert_id = $msgthread_id;

        if ($do_shorten && $msgthread_id !~ /^[0-9a-f]{3}\z/) {
            my $target_len = $min_len + $is_matrix;
            my $word_len = $raw_word_len + $is_matrix;
            my $len = ($word_len > $target_len) ? $word_len : $target_len;
            my $full_len = length($msgthread_id);

            my $bucket = $prefix_buckets{substr($msgthread_id, 0, $target_len)};
            if ($bucket && @$bucket > 1) {
                while ($len < $full_len) {
                    my $prefix = substr($msgthread_id, 0, $len);
                    my $collision = 0;
                    for my $other (@$bucket) {
                        next if $other eq $msgthread_id;
                        if (rindex($other, $prefix, 0) == 0) {
                            $collision = 1;
                            last;
                        }
                    }
                    last unless $collision;
                    $len++;
                }
            }
            $insert_id = substr($msgthread_id, 0, $len);
        }

        # If Irssi split at '$', $linestart already contains '@@$' (or '>[<N><l|w|c>]@@$'). Only complete the remainder.
        if ($linestart_at_dollar) {
            push(@$complist, $is_matrix ? substr($insert_id, 1) : $insert_id);
        } elsif ($linestart_at) {
            push(@$complist, $insert_id);
        } else {
            push(@$complist, "${quote_prefix}\@\@${insert_id}");
        }
    }
}
Irssi::signal_add_last('complete word', 'signal_complete_word_msgthread_id');

my $MSGTHREADID_CACHE_STATS = 0;
my $MSGTHREADID_MOST_RECENT_CACHE_STATS = 0;

sub _parse_msgthreadid {
    my ($msg) = @_;

    # Mattermost, Matrix, Slack, MSTeams, Google Chat, and Rocket.Chat message/thread IDs.
    if (index($msg, '@@') != -1 && $msg =~ $RE_MSG_THREAD_AT) {
        my ($raw_thread_color, $msgthreadid, $raw_post_color, $msgpostid) = ($1, $3, $4, defined($5) ? $5 : '');
        my $thread_is_short = ($msgthreadid =~ s/…\z//) || ($msgthreadid !~ $THREAD_ID_CANONICAL_FULL_RE) ? 1 : 0;
        my $post_is_short   = ($msgpostid ne '') && (($msgpostid =~ s/…\z//) || ($msgpostid !~ $THREAD_ID_CANONICAL_FULL_RE)) ? 1 : 0;
        return (
            $msgthreadid, $msgpostid,
            normalize_mirc_color($raw_thread_color),
            normalize_mirc_color($raw_post_color),
            $thread_is_short, $post_is_short, 0
        );
    }
    # matterircd generated 3-letter hexadecimal.
    elsif ($msg =~ $RE_MSG_THREAD_3HEX_START || $msg =~ $RE_MSG_THREAD_3HEX_END) {
        return ($2, '', normalize_mirc_color($1), undef, 0, 0, 0);
    }
    # matterircd generated 3-letter hexadecimal replying to threads.
    elsif ($msg =~ $RE_MSG_THREAD_3HEX) {
        my ($raw_thread_color, $msgthreadid, $raw_post_color, $msgpostid) = ($1, $3, $4, defined($5) ? $5 : '');
        return (
            $msgthreadid, $msgpostid,
            normalize_mirc_color($raw_thread_color),
            normalize_mirc_color($raw_post_color),
            0, 0, 0
        );
    }
    # matterircd generated 3-letter hexadecimal replying to threads (legacy).
    elsif (index($msg, '->') != -1 && ($msg =~ $RE_MSG_THREAD_3HEX_LEGACY_START || $msg =~ $RE_MSG_THREAD_3HEX_LEGACY_END)) {
        return ($2, '', normalize_mirc_color($1), undef, 0, 0, 1);
    }

    return;
}

sub _store_msgthreadid_cache {
    my ($server, $nick, $target, $msgid, $msgpostid, $srv_thread_color, $srv_post_color, $thread_is_short, $post_is_short) = @_;

    my $cache_size = $CFG_MSGTHREADID_CACHE_SIZE;
    return unless $cache_size;

    # Ignore nicks configured to be ignored such as bots.
    if (nick_ignored($nick)) {
        # But not if the channel is in matterircd_complete_channel_dont_ignore.
        if (!channel_dont_ignore($target)) {
            return;
        }
    }

    my $key;
    if (defined($target) && (substr($target, 0, 1) eq '#' || $nick eq $server->{nick})) {
        # It's a channel, or a self-message in a private query, so use $target
        $key = $target;
    } else {
        # It's a private query so use $nick
        $key = $nick;
    }

    # Reset the keybind cycle pointer since a new valid message arrived,
    # unless the user is actively cycling through threads with Ctrl+G.
    $MSGTHREADID_CACHE_INDEX = 0 unless $MSGTHREADID_CACHE_SEARCH_ENABLED;

    # Parent / thread ID.
    if ($thread_is_short) {
        $MSGTHREADID_SERVER_SHORT{$key}{$msgid} = 1;
    } else {
        delete $MSGTHREADID_SERVER_SHORT{$key}{$msgid} if $MSGTHREADID_SERVER_SHORT{$key};
    }
    if (!defined($MSGTHREADID_LAST_NICK{$key}{$msgid}) || $MSGTHREADID_LAST_NICK{$key}{$msgid} ne $nick) {
        $MSGTHREADID_LAST_NICK{$key}{$msgid} = $nick;
        $CACHE_DIRTY = 1;
    }
    if (defined $srv_thread_color) {
        if (!defined($MSGTHREADID_SERVER_COLOR{$key}{$msgid}) || $MSGTHREADID_SERVER_COLOR{$key}{$msgid} ne $srv_thread_color) {
            $MSGTHREADID_SERVER_COLOR{$key}{$msgid} = $srv_thread_color;
            $CACHE_DIRTY = 1;
        }
    }
    if ($nick eq $server->{nick}) {
        $MSGTHREADID_CACHE_SEARCH_RECENT{$key} = $msgid;
        $MSGTHREADID_CACHE_SEARCH_RECENT_TIME{$key} = time();
    }
    if (cache_store(\@{$MSGTHREADID_CACHE{$key}}, $msgid, $cache_size)) {
        stats_increment(\$MSGTHREADID_CACHE_STATS);
        $CACHE_DIRTY = 1;
    }

    # Most recent post / reply to thread (kept in most-recent cache only).
    if ($msgpostid ne '') {
        my $eff_srv_post_color = defined($srv_post_color) ? $srv_post_color : $srv_thread_color;
        if ($post_is_short) {
            $MSGTHREADID_SERVER_SHORT{$key}{$msgpostid} = 1;
        } else {
            delete $MSGTHREADID_SERVER_SHORT{$key}{$msgpostid} if $MSGTHREADID_SERVER_SHORT{$key};
        }
        if (!defined($MSGTHREADID_LAST_NICK{$key}{$msgpostid}) || $MSGTHREADID_LAST_NICK{$key}{$msgpostid} ne $nick) {
            $MSGTHREADID_LAST_NICK{$key}{$msgpostid} = $nick;
            $CACHE_DIRTY = 1;
        }
        if (defined $eff_srv_post_color) {
            if (!defined($MSGTHREADID_SERVER_COLOR{$key}{$msgpostid}) || $MSGTHREADID_SERVER_COLOR{$key}{$msgpostid} ne $eff_srv_post_color) {
                $MSGTHREADID_SERVER_COLOR{$key}{$msgpostid} = $eff_srv_post_color;
                $CACHE_DIRTY = 1;
            }
        }
        if (cache_store(\@{$MSGTHREADID_MOST_RECENT_CACHE{$key}}, $msgpostid, $cache_size)) {
            stats_increment(\$MSGTHREADID_MOST_RECENT_CACHE_STATS);
            $CACHE_DIRTY = 1;
        }
    }

    # Include parent/thread ID in most recent, right at the beginning for more accurate auto completion
    if (cache_store(\@{$MSGTHREADID_MOST_RECENT_CACHE{$key}}, $msgid, $cache_size)) {
        stats_increment(\$MSGTHREADID_MOST_RECENT_CACHE_STATS);
        $CACHE_DIRTY = 1;
    }

    $last_preview_key = undef if defined $last_preview_key;

    # %MSGTHREADID_LAST_NICK and %MSGTHREADID_SERVER_COLOR are only read for
    # IDs still in the caches, don't let them grow with every ID ever seen.
    my $last_nick = $MSGTHREADID_LAST_NICK{$key};
    my $cached = @{$MSGTHREADID_CACHE{$key}} + @{$MSGTHREADID_MOST_RECENT_CACHE{$key}};
    if ($last_nick && keys(%$last_nick) > 2 * $cached + 16) {
        my %keep = map { $_ => $last_nick->{$_} } grep { exists $last_nick->{$_} }
            (@{$MSGTHREADID_CACHE{$key}}, @{$MSGTHREADID_MOST_RECENT_CACHE{$key}});
        $MSGTHREADID_LAST_NICK{$key} = \%keep;
    }

    my $srv_colors = $MSGTHREADID_SERVER_COLOR{$key};
    if ($srv_colors && keys(%$srv_colors) > 2 * $cached + 16) {
        my %keep = map { $_ => $srv_colors->{$_} } grep { exists $srv_colors->{$_} }
            (@{$MSGTHREADID_CACHE{$key}}, @{$MSGTHREADID_MOST_RECENT_CACHE{$key}});
        $MSGTHREADID_SERVER_COLOR{$key} = \%keep;
    }

    my $srv_short = $MSGTHREADID_SERVER_SHORT{$key};
    if ($srv_short && keys(%$srv_short) > 2 * $cached + 16) {
        my %keep = map { $_ => $srv_short->{$_} } grep { exists $srv_short->{$_} }
            (@{$MSGTHREADID_CACHE{$key}}, @{$MSGTHREADID_MOST_RECENT_CACHE{$key}});
        $MSGTHREADID_SERVER_SHORT{$key} = \%keep;
    }

    # Track last message's IDs per channel for permalink generation.
    my $last_ch = ($LAST_CHANNEL_MSGTHREAD{$key} //= {});
    $last_ch->{thread_id} = $msgid;
    $last_ch->{post_id}   = $msgpostid;
}

sub cmd_matterircd_complete_msgthreadid_cache_clear {
    my ($data, $server, $wi) = @_;

    return unless chatnet_enabled($server);
    if (not $data) {
        return unless ref $wi and ($wi->{type} eq 'CHANNEL' or $wi->{type} eq 'QUERY');
    }

    my $channel = $data ? $data : $wi->{name};
    # Remove leading and trailing whitespace.
    $channel =~ tr/ \t//d;

    if ($channel eq '*') {
        %MSGTHREADID_CACHE = ();
        %MSGTHREADID_MOST_RECENT_CACHE = ();
        %MSGTHREADID_LAST_NICK = ();
        %MSGTHREADID_SERVER_COLOR = ();
        %MSGTHREADID_SERVER_SHORT = ();
        %LAST_CHANNEL_MSGTHREAD = ();
        %MSGTHREADID_CACHE_SEARCH_RECENT = ();
        %MSGTHREADID_CACHE_SEARCH_RECENT_TIME = ();
        stats_increment(\$MSGTHREADID_CACHE_STATS);
        stats_increment(\$MSGTHREADID_MOST_RECENT_CACHE_STATS);
        $CACHE_DIRTY = 1;
        $last_preview_key = undef;
        _wi_print($wi, "matterircd_complete message/thread ID cache cleared");
        return;
    }

    delete $MSGTHREADID_CACHE{$channel};
    delete $MSGTHREADID_MOST_RECENT_CACHE{$channel};
    delete $MSGTHREADID_LAST_NICK{$channel};
    delete $MSGTHREADID_SERVER_COLOR{$channel};
    delete $MSGTHREADID_SERVER_SHORT{$channel};
    delete $LAST_CHANNEL_MSGTHREAD{$channel};
    delete $MSGTHREADID_CACHE_SEARCH_RECENT{$channel};
    delete $MSGTHREADID_CACHE_SEARCH_RECENT_TIME{$channel};
    stats_increment(\$MSGTHREADID_CACHE_STATS);
    stats_increment(\$MSGTHREADID_MOST_RECENT_CACHE_STATS);
    $CACHE_DIRTY = 1;
    $last_preview_key = undef;
    _wi_print($wi, "matterircd_complete message/thread ID cache cleared for ${channel}");
}
# Using _purge instead of _clear to avoid accidentally clearing on first tab-completion.
Irssi::command_bind('matterircd_complete_msgthreadid_cache_purge', 'cmd_matterircd_complete_msgthreadid_cache_clear');
#Irssi::command_bind('matterircd_complete_cache_clear_msgthreadid', 'cmd_matterircd_complete_msgthreadid_cache_clear');

Irssi::settings_add_bool('matterircd_complete', 'matterircd_complete_reply_msg_thread_id_at_start', 1);

sub signal_message_own_msgthreadid {
    my($server, $msg, $target, @rest) = @_;

    return unless chatnet_enabled($server);
    my $cache_size = $CFG_MSGTHREADID_CACHE_SIZE;
    return unless $cache_size;

    my $c0 = substr($msg, 0, 1);
    return if $c0 ne '@' && $c0 ne '>';

    my ($msgthreadid, $quote_prefix, $quotepostid, $self_quote, $reaction) = ('', '', '', '', '');
    my $is_unthreaded_quote = 0;

    if ($c0 eq '>' && $msg =~ s/^($QUOTE_PREFIX_RE)\@\@($THREAD_ID_ANY_RE|$HISTORY_ID_RE)\s+//) {
        # Form 1: unthreaded quote (>@@<POST_ID> <msg> / ><N><l|w|c>@@<POST_ID> <msg>)
        $quote_prefix = $1;
        $msgthreadid = $2;
        $is_unthreaded_quote = 1;
    } elsif ($c0 eq '@' && $msg =~ s/^\@\@($THREAD_ID_ANY_RE|$HISTORY_ID_RE)\s+($QUOTE_PREFIX_RE)\@\@($THREAD_ID_ANY_RE|$HISTORY_ID_RE)\s+//) {
        # Form 3: explicit-thread / cross-post quote (@@<THREAD_ID> >[<mod>]@@<POST_ID> <msg>)
        $msgthreadid = $1;
        $quote_prefix = $2;
        $quotepostid = $3;
    } elsif ($c0 eq '@' && $msg =~ s/^\@\@($THREAD_ID_ANY_RE|$HISTORY_ID_RE)\s+($QUOTE_PREFIX_RE)\@\s+//) {
        # Form 2: self-quote reply (@@<POST_ID> >[<mod>]@ <msg>)
        $msgthreadid = $1;
        $self_quote = $2;
    } elsif ($c0 eq '@' && $msg =~ /^\@\@($THREAD_ID_ANY_RE|$HISTORY_ID_RE)\s+([+-]:\S+:)?/) {
        # Regular thread reply or reaction (manual blockquotes like @@<ID> > text stay untouched)
        $msgthreadid = $1;
        $reaction = defined($2) ? $2 : '';
        substr($msg, 0, defined($2) ? $-[2] : $+[0], '');
    } else {
        return;
    }

    my $thread_color_id = $msgthreadid;
    if ($msgthreadid !~ /^$HISTORY_ID_RE\z/) {
        my ($matched_id, $match_count) = msgthreadid_find($target, $msgthreadid);
        $thread_color_id = $matched_id if $matched_id && $match_count == 1;
    }
    my $post_color_id = $quotepostid;
    if ($quotepostid ne '' && $quotepostid !~ /^$HISTORY_ID_RE\z/) {
        my ($matched_qid, $qmatch_count) = msgthreadid_find($target, $quotepostid);
        $post_color_id = $matched_qid if $matched_qid && $qmatch_count == 1;
    }

    if ($thread_color_id !~ /^$HISTORY_ID_RE\z/) {
        # Skip root-thread cache update for reactions and unthreaded >@@ quotes,
        # since neither replies in-thread and the ID may be a child post ID.
        my $found_in_recent = 0;
        if (($reaction ne '' || $is_unthreaded_quote) && exists $MSGTHREADID_CACHE{$target}) {
            for my $id (@{$MSGTHREADID_CACHE{$target}}) {
                if ($id eq $thread_color_id) {
                    $found_in_recent = 1;
                    last;
                }
            }
        }

        if (not $found_in_recent) {
            # Only conversation replies become sticky and enter the root thread cycle cache
            if ($reaction eq '' && !$is_unthreaded_quote) {
                $MSGTHREADID_CACHE_SEARCH_RECENT{$target} = $thread_color_id;
                $MSGTHREADID_CACHE_SEARCH_RECENT_TIME{$target} = time();

                if (cache_store(\@{$MSGTHREADID_CACHE{$target}}, $thread_color_id, $cache_size)) {
                    $MSGTHREADID_CACHE_INDEX = 0;
                    stats_increment(\$MSGTHREADID_CACHE_STATS);
                    $CACHE_DIRTY = 1;
                    $last_preview_key = undef if defined $last_preview_key;
                }
            }

            # Reactions and quotes can still refresh their place in the general most-recent cache for Tab completion
            if (cache_store(\@{$MSGTHREADID_MOST_RECENT_CACHE{$target}}, $thread_color_id, $cache_size)) {
                $MSGTHREADID_CACHE_INDEX = 0;
                stats_increment(\$MSGTHREADID_MOST_RECENT_CACHE_STATS);
                $CACHE_DIRTY = 1;
                $last_preview_key = undef if defined $last_preview_key;
            }
        }
    }

    # For cross-post quotes, refresh the quoted post ID in the most-recent cache only
    if ($post_color_id ne '' && $post_color_id !~ /^$HISTORY_ID_RE\z/ && $post_color_id ne $thread_color_id) {
        my $in_root = 0;
        if (exists $MSGTHREADID_CACHE{$target}) {
            for my $id (@{$MSGTHREADID_CACHE{$target}}) {
                if ($id eq $post_color_id) {
                    $in_root = 1;
                    last;
                }
            }
        }
        if (!$in_root) {
            if (cache_store(\@{$MSGTHREADID_MOST_RECENT_CACHE{$target}}, $post_color_id, $cache_size)) {
                $MSGTHREADID_CACHE_INDEX = 0;
                stats_increment(\$MSGTHREADID_MOST_RECENT_CACHE_STATS);
                $CACHE_DIRTY = 1;
                $last_preview_key = undef if defined $last_preview_key;
            }
        }
    }

    my $thread_color = resolve_thread_color($thread_color_id, $target);
    my $post_color = ($post_color_id ne '') ? resolve_thread_color($post_color_id, $target) : '';
    $post_color = '' if $post_color eq $thread_color;
    my $reset_code = $CFG_THREAD_ID_COLORS ? "\x0f" : "\x03";
    my $color_end = ($thread_color ne '') ? $reset_code : '';

    my $len = $CFG_SHORTEN_LEN;
    # Shorten to length configured. We use unicode ellipsis (...)
    # here to both allow word selection to just select parts of
    # the message/thread ID when copying & pasting and save on
    # screen real estate.
    my $short_id = ($msgthreadid =~ /^$HISTORY_ID_RE\z/ || $msgthreadid =~ /^[0-9a-f]{3}\z/)
        ? $msgthreadid : shorten_thread_id($msgthreadid, $len);

    my $badge;
    if ($is_unthreaded_quote) {
        $badge = "${thread_color}[${quote_prefix}${short_id}]${color_end}";
    } else {
        my $reply_prefix = $CFG_OVERRIDE_REPLY_PREFIX;
        if ($quotepostid ne '') {
            my $short_quote = ($quotepostid =~ /^$HISTORY_ID_RE\z/ || $quotepostid =~ /^[0-9a-f]{3}\z/)
                ? $quotepostid : shorten_thread_id($quotepostid, $len);
            if ($post_color ne '') {
                my $restore_color = ($thread_color ne '') ? $thread_color : $reset_code;
                $badge = "${thread_color}[${reply_prefix}${short_id} ${post_color}${quote_prefix}${short_quote}${restore_color}]${color_end}";
            } else {
                $badge = "${thread_color}[${reply_prefix}${short_id} ${quote_prefix}${short_quote}]${color_end}";
            }
        } elsif ($self_quote ne '') {
            $badge = "${thread_color}[${reply_prefix}${short_id} ${self_quote}\@]${color_end}";
        } else {
            $badge = "${thread_color}[${reply_prefix}${short_id}]${color_end}";
        }
    }

    if ($CFG_REPLY_AT_START) {
        $msg = "${badge} ${msg}";
    } else {
        $msg = "${msg} ${badge}";
    }

    # Reset message_thread_id_search
    $MSGTHREADID_CACHE_INDEX = 0;

    Irssi::signal_continue($server, $msg, $target, @rest);
}
Irssi::signal_add_last('message own_public', 'signal_message_own_msgthreadid');
Irssi::signal_add_last('message own_private', 'signal_message_own_msgthreadid');

sub msgthreadid_find {
    my ($target, $id) = @_;

    return unless defined $id;
    $id =~ s/…\z//;
    return unless length($id);

    my $want_all = wantarray;
    my $bare_id = (substr($id, 0, 1) eq '$') ? substr($id, 1) : $id;
    return unless length($bare_id);
    my @matches;
    my %seen;

    # Search most recent cache first (replies to posts, reactions, etc.)
    if (exists $MSGTHREADID_MOST_RECENT_CACHE{$target}) {
        for my $cached_id (@{$MSGTHREADID_MOST_RECENT_CACHE{$target}}) {
            my $matched = (substr($cached_id, 0, 1) eq '$')
                ? (rindex($cached_id, $bare_id, 1) == 1)
                : (rindex($cached_id, $bare_id, 0) == 0);
            if ($matched) {
                return $cached_id unless $want_all;
                if (!$seen{$cached_id}++) {
                    push(@matches, $cached_id);
                    return ($matches[0], scalar @matches) if @matches >= 2;
                }
            }
        }
    }

    # Search main thread ID cache
    if (exists $MSGTHREADID_CACHE{$target}) {
        for my $cached_id (@{$MSGTHREADID_CACHE{$target}}) {
            my $matched = (substr($cached_id, 0, 1) eq '$')
                ? (rindex($cached_id, $bare_id, 1) == 1)
                : (rindex($cached_id, $bare_id, 0) == 0);
            if ($matched) {
                return $cached_id unless $want_all;
                if (!$seen{$cached_id}++) {
                    push(@matches, $cached_id);
                    return ($matches[0], scalar @matches) if @matches >= 2;
                }
            }
        }
    }

    return wantarray ? ($matches[0], scalar @matches) : $matches[0];
}

my $preview_tag;

Irssi::statusbar_item_register('matterircd_thread', '$0', 'sb_matterircd_thread');
Irssi::statusbar_item_register('matterircd_thread_full', '$0', 'sb_matterircd_thread_full');

sub sb_matterircd_thread {
    my ($item, $get_size_only) = @_;
    return _sb_matterircd_thread_render($item, $get_size_only, $current_thread_preview, 0);
}

sub sb_matterircd_thread_full {
    my ($item, $get_size_only) = @_;
    return _sb_matterircd_thread_render($item, $get_size_only, $current_thread_preview_full, 1);
}

sub _sb_matterircd_thread_render {
    my ($item, $get_size_only, $text, $use_sb) = @_;
    my $window = Irssi::active_win();

    return $item->default_handler($get_size_only, '', '', 1)
        unless $window && $window->{active_server} && $window->{active};

    my $server = $window->{active_server};
    return $item->default_handler($get_size_only, '', '', 1)
        unless chatnet_enabled($server);

    if (length($text)) {
        if ($use_sb) {
            return $item->default_handler($get_size_only, "{sb $text%n}", '', 0);
        }
        return $item->default_handler($get_size_only, $text, '', 1);
    }

    $item->default_handler($get_size_only, '', '', 1);
}

sub queue_thread_preview {
    my $server = Irssi::active_server();
    return unless chatnet_enabled($server);

    Irssi::timeout_remove($preview_tag) if $preview_tag;
    # 10ms delay allows Irssi's input buffer to update after the keystroke
    $preview_tag = Irssi::timeout_add_once(10, \&update_thread_preview, undef);
}

sub signal_gui_key_pressed_preview {
    my ($key) = @_;

    return unless chatnet_enabled(Irssi::active_server());

    # Avoid scheduling a 10ms timer on every keystroke during normal typing.
    if ($current_thread_preview eq '' && $current_thread_preview_full eq ''
        && $key >= 32 && $key <= 126 && $key != 64 && $key != 62) {
        my $c0 = substr(Irssi::parse_special('$L'), 0, 1);
        return if $c0 ne '@' && $c0 ne '>';
    }

    Irssi::timeout_remove($preview_tag) if $preview_tag;
    # 10ms delay allows Irssi's input buffer to update after the keystroke
    $preview_tag = Irssi::timeout_add_once(10, \&update_thread_preview, undef);
}

sub thread_color_format {
    my ($str, $channel) = @_;

    if (!$CFG_THREAD_ID_COLORS) {
        my $srv_color = get_server_thread_color($str, $channel);
        return defined($srv_color) ? (mirc_color_to_format($srv_color) || '%n') : '%n';
    }

    if ($CFG_THREAD_ID_COLOR != -1) {
        return $CFG_FIXED_COLOR_FMT;
    }

    return $THREAD_COLOR_FMT[_thread_color_slot($str)];
}

Irssi::settings_add_bool('matterircd_complete', 'matterircd_complete_live_thread_preview_hide_nick', 0);

sub update_thread_preview {
    $preview_tag = undef;

    my $input = Irssi::parse_special('$L');
    if ($current_thread_preview eq '' && $current_thread_preview_full eq ''
        && substr($input, 0, 2) ne '@@' && substr($input, 0, 1) ne '>') {
        return;
    }

    my $window = Irssi::active_win();
    unless ($window && $window->{active} && chatnet_enabled($window->{active_server})) {
        $last_preview_key = undef;
        if ($current_thread_preview ne '' || $current_thread_preview_full ne '') {
            $current_thread_preview = '';
            $current_thread_preview_full = '';
            Irssi::statusbar_items_redraw('matterircd_thread');
            Irssi::statusbar_items_redraw('matterircd_thread_full');
        }
        return;
    }

    my $new_preview = '';
    my $new_preview_full = '';

    if ($input =~ /^((?:$QUOTE_PREFIX_RE)?)\@\@($THREAD_ID_PARTIAL_RE)/) {
        my $quote = $1;
        my $id = $2;
        my $target = $window->{active}->{name};

        my ($qprefix, $qid, $self_quote) = ('', '', '');
        if ($quote eq '') {
            my $after = substr($input, $+[0]);
            if ($after =~ /^\s+($QUOTE_PREFIX_RE)\@\@($THREAD_ID_PARTIAL_RE)/) {
                ($qprefix, $qid) = ($1, $2);
            } elsif ($after =~ /^\s+($QUOTE_PREFIX_RE)\@(?:\s|$)/) {
                $self_quote = $1;
            }
        }

        my $cache_key = "$target\0$quote\0$id\0$qprefix\0$qid\0$self_quote";
        return if defined($last_preview_key) && $cache_key eq $last_preview_key;
        $last_preview_key = $cache_key;

        my $full_id = msgthreadid_find($target, $id);

        my $reply_prefix = $quote ne '' ? $quote : $CFG_OVERRIDE_REPLY_PREFIX;
        my $len = $CFG_THREAD_ID_MIN || $CFG_SHORTEN_LEN;
        my $hide_nick = $CFG_LIVE_PREVIEW_HIDE_NICK;

        my ($thread_color_fmt, $part_compact, $part_full);
        if ($full_id) {
            $thread_color_fmt = thread_color_format($full_id, $target);
            my $display_id = shorten_thread_id($full_id, $len);

            # Escape '$' for Irssi format strings so Matrix IDs aren't parsed as expandos
            (my $safe_display_id = $display_id) =~ s/\$/\$\$/g;
            (my $safe_full_id    = $full_id)    =~ s/\$/\$\$/g;

            $part_compact = "${thread_color_fmt}${reply_prefix}${safe_display_id}";

            # Full preview with author for window bar
            my $author = $MSGTHREADID_LAST_NICK{$target}{$full_id};
            my $author_fmt = (!$hide_nick && defined $author && length $author) ? " %K(\@${author}%K)" : "";
            $part_full = "${thread_color_fmt}${reply_prefix}${safe_full_id}${author_fmt}";
        } else {
            $thread_color_fmt = '%R';
            (my $safe_id = $id) =~ s/\$/\$\$/g;
            $part_compact = "%R${reply_prefix}${safe_id}?";
            $part_full    = "%R${reply_prefix}${safe_id}?";
        }

        # Show cross-post quote (>[<mod>]@@<id>) or self-quote (>[<mod>]@) suffix
        if ($qid ne '') {
            my $full_qid = msgthreadid_find($target, $qid);
            if ($full_qid) {
                my $q_color_fmt = thread_color_format($full_qid, $target);
                my $q_display_id = shorten_thread_id($full_qid, $len);
                (my $safe_q_display = $q_display_id) =~ s/\$/\$\$/g;
                (my $safe_q_full    = $full_qid)     =~ s/\$/\$\$/g;

                $part_compact .= " ${q_color_fmt}${qprefix}${safe_q_display}";

                my $q_author = $MSGTHREADID_LAST_NICK{$target}{$full_qid};
                my $q_author_fmt = (!$hide_nick && defined $q_author && length $q_author) ? " %K(\@${q_author}%K)" : "";
                $part_full .= " ${q_color_fmt}${qprefix}${safe_q_full}${q_author_fmt}";
            } else {
                (my $safe_qid = $qid) =~ s/\$/\$\$/g;
                $part_compact .= " %R${qprefix}${safe_qid}?";
                $part_full    .= " %R${qprefix}${safe_qid}?";
            }
        } elsif ($self_quote ne '') {
            $part_compact .= " ${self_quote}\@";
            $part_full    .= " ${thread_color_fmt}${self_quote}\@";
        }

        $new_preview      = "%K[${part_compact}%n%K] ";
        $new_preview_full = "%K[${part_full}%n%K]";
    } else {
        $last_preview_key = undef;
    }

    if ($new_preview ne $current_thread_preview || $new_preview_full ne $current_thread_preview_full) {
        $current_thread_preview = $new_preview;
        $current_thread_preview_full = $new_preview_full;
        Irssi::statusbar_items_redraw('matterircd_thread');
        Irssi::statusbar_items_redraw('matterircd_thread_full');
    }
}

Irssi::signal_add('gui key pressed', \&signal_gui_key_pressed_preview);

sub signal_send_text {
    my ($line, $server, $wi) = @_;

    return unless chatnet_enabled($server);
    return unless $server && $wi;
    return unless $wi->{type} eq 'CHANNEL' || $wi->{type} eq 'QUERY';
    return unless $CFG_MSGTHREADID_CACHE_SIZE;

    my $modified = 0;
    my $c0 = substr($line, 0, 1);

    if (($c0 eq '@' || $c0 eq '>') && $line =~ /^((?:$QUOTE_PREFIX_RE)?)\@\@($THREAD_ID_PARTIAL_RE|$HISTORY_ID_RE)(\s.*)?$/) {
        my $quote = $1;
        my $id = $2;
        my $rest = $3 // '';
        my $target = $wi->{name};

        # Prevent sending an accidental bare thread/quote ID without message content
        if ($rest !~ /\S/
            || ($quote eq '' && $rest =~ /^\s+$QUOTE_PREFIX_RE(?:\@|\@\@(?:$THREAD_ID_PARTIAL_RE|$HISTORY_ID_RE)?)\s*$/)) {
            Irssi::signal_stop();
            Irssi::gui_input_set($line =~ /\s$/ ? $line : "${line} ");
            return;
        }

        $last_preview_key = undef;
        if ($current_thread_preview ne '' || $current_thread_preview_full ne '') {
            $current_thread_preview = '';
            $current_thread_preview_full = '';
            Irssi::statusbar_items_redraw('matterircd_thread');
            Irssi::statusbar_items_redraw('matterircd_thread_full');
        }

        if ($id !~ /^$HISTORY_ID_RE\z/) {
            if ($id =~ s/…\z//) {
                $modified = 1;
            }
            my $full_id = msgthreadid_find($target, $id);
            if ($full_id && $full_id ne $id && !is_server_short_id($target, $full_id)) {
                $id = $full_id;
                $modified = 1;
            }
        }

        # Expand cross-post quote ID in @@<THREAD_ID> >[<N><l|w|c>]@@<POST_ID> <msg>
        if ($quote eq '' && $rest =~ /^(\s+$QUOTE_PREFIX_RE\@\@)($THREAD_ID_PARTIAL_RE)(\s.*)$/) {
            my ($qprefix, $qid, $qrest) = ($1, $2, $3);
            my $qmod = ($qid =~ s/…\z//) ? 1 : 0;
            my $full_qid = msgthreadid_find($target, $qid);
            if ($full_qid && $full_qid ne $qid && !is_server_short_id($target, $full_qid)) {
                $qid = $full_qid;
                $qmod = 1;
            }
            if ($qmod) {
                $rest = "${qprefix}${qid}${qrest}";
                $modified = 1;
            }
        }

        if ($modified) {
            $line = "${quote}\@\@${id}${rest}";
            Irssi::signal_continue($line, $server, $wi);
        }
    } elsif ($current_thread_preview ne '' || $current_thread_preview_full ne '') {
        $last_preview_key = undef;
        $current_thread_preview = '';
        $current_thread_preview_full = '';
        Irssi::statusbar_items_redraw('matterircd_thread');
        Irssi::statusbar_items_redraw('matterircd_thread_full');
    }
}
Irssi::signal_add_first('send text', 'signal_send_text');


#==============================================================================

# Adds tab-complete or keybinding insertion of nicknames for users in
# the current channel. Similar to irssi's builtin, recently active
# users/nicks will be first in the completion list.


Irssi::settings_add_int('matterircd_complete', 'matterircd_complete_nick_cache_size', 16);

my %NICKNAMES_CACHE;
sub cmd_matterircd_complete_nick_cache_dump {
    my ($data, $server, $wi) = @_;

    return unless chatnet_enabled($server);
    if (not $data) {
        return unless ref $wi and ($wi->{type} eq 'CHANNEL' or $wi->{type} eq 'QUERY');
    }

    my $channel = $data ? $data : $wi->{name};
    # Remove leading and trailing whitespace.
    $channel =~ tr/ \t//d;

    _wi_print($wi, "${channel}: Nicknames cache");

    if ((not exists($NICKNAMES_CACHE{$channel})) || (scalar @{$NICKNAMES_CACHE{$channel}} == 0)) {
        _wi_print($wi,"${channel}: Empty");
        return;
    }

    foreach my $nick (@{$NICKNAMES_CACHE{$channel}}) {
        _wi_print($wi, "${channel}: ${nick}");
    }
    _wi_print($wi, "${channel}: Total: " . scalar @{$NICKNAMES_CACHE{$channel}});
}
Irssi::command_bind('matterircd_complete_nick_cache_dump', 'cmd_matterircd_complete_nick_cache_dump');

sub signal_complete_word_nicks {
    my ($complist, $window, $word, $linestart, $want_space) = @_;

    return unless chatnet_enabled($window->{active_server});
    return if substr($word, 0, 2) eq '@@' || $word =~ /^$QUOTE_PREFIX_RE\@/;
    return unless $window->{active} and $window->{active}->{type} eq 'CHANNEL';

    if (substr($word, 0, 1) eq '@') {
        $word = substr($word, 1);
    }
    my $compl_char = Irssi::settings_get_str('completion_char');
    my $own_nick = $window->{active}->{ownnick}->{nick};
    my $lc_word = lc($word);
    my $wlen = length($word);

    # We need to store the results in a temporary array so we can
    # sort.
    my @tmp;
    foreach my $cur ($window->{active}->nicks()) {
        my $nick = $cur->{nick};
        # Ignore our own nick.
        if ($nick eq $own_nick) {
            next;
        }
        # Ignore nicks configured to be ignored such as bots.
        elsif (nick_ignored($nick)) {
            next;
        }
        # Only those matching partial word.
        elsif ($wlen == 0 || lc(substr($nick, 0, $wlen)) eq $lc_word) {
            push(@tmp, $nick);
        }
    }
    @tmp = sort @tmp;
    my %in_channel = map { $_ => 1 } @tmp;

    my $prefix = '@';
    # Commands taking standard IRC nicknames without the Mattermost '@' prefix.
    # Irssi omits trailing whitespace from $linestart, so \b is used instead of \s+.
    if ($linestart && $linestart =~ /^\s*\/(?:whois|wii?|w)\b/i) {
        $prefix = '';
    }

    foreach my $nick (@tmp) {
        # Only add completion character on line start.
        if (not $linestart) {
            push(@$complist, "${prefix}${nick}${compl_char}");
        } else {
            push(@$complist, "${prefix}${nick}");
        }
    }

    return unless exists($NICKNAMES_CACHE{$window->{active}->{name}});

    # We use the populated cache so frequent and active users in
    # channel come before those idling there. e.g. In a channel where
    # @barryp talks more often, it will come before @barry-m. We also
    # want to make sure users are still in channel for those still in
    # the cache.
    foreach my $nick (reverse @{$NICKNAMES_CACHE{$window->{active}->{name}}}) {
        my $nick_compl;
        # Only add completion character on line start.
        if (not $linestart) {
            $nick_compl = "${prefix}${nick}${compl_char}";
        } else {
            $nick_compl = "${prefix}${nick}";
        }
        # Skip over if nick is already first in completion list.
        if ((scalar(@{$complist}) > 0) and ($nick_compl eq $complist->[0])) {
            next;
        }
        # Only add to completion list if user/nick is online and in channel.
        elsif ($in_channel{$nick}) {
            unshift(@$complist, $nick_compl);
        }
    }
}
Irssi::signal_add('complete word', 'signal_complete_word_nicks');

my $NICKNAMES_CACHE_STATS = 0;

sub signal_message_own_public_nicks {
    my($server, $msg, $target) = @_;

    return unless chatnet_enabled($server);
    my $cache_size = $CFG_NICK_CACHE_SIZE;
    return unless $cache_size;

    return unless substr($msg, 0, 1) eq '@' && substr($msg, 0, 2) ne '@@';
    if ($msg !~ /^@([^@ \t,\)]+)/) {
        return;
    }
    my $mention = $1;
    $mention =~ s/:+\z//;

    # We want to make sure that the nick or user is still online and
    # in the channel.
    my $wi = $server->window_item_find($target);
    return unless defined $wi && $wi->{type} eq 'CHANNEL';

    my $cur = $wi->nick_find($mention);
    if ($cur && $cur->{nick} eq $mention) {
        if (cache_store(\@{$NICKNAMES_CACHE{$target}}, $cur->{nick}, $cache_size)) {
            stats_increment(\$NICKNAMES_CACHE_STATS);
        }
    }
}
Irssi::signal_add_last('message own_public', 'signal_message_own_public_nicks');

my @NICKNAMES_CACHE_SEARCH;
my $NICKNAMES_CACHE_SEARCH_ENABLED = 0;
my $NICKNAMES_CACHE_SEARCH_TARGET = '';
my $NICKNAMES_CACHE_INDEX = 0;
sub cmd_nicknames_search {
    my ($data, $server, $wi) = @_;

    return unless chatnet_enabled($server);
    return unless ref $wi and $wi->{type} eq 'CHANNEL';

    # Use a frozen snapshot while cycling with Ctrl+F instead of rebuilding and
    # sorting the full channel nicklist on every keypress.
    if (!$NICKNAMES_CACHE_SEARCH_ENABLED || $NICKNAMES_CACHE_SEARCH_TARGET ne $wi->{name}) {
        my $own_nick = $wi->{ownnick}->{nick};

        @NICKNAMES_CACHE_SEARCH = ();
        my %in_channel;
        foreach my $cur ($wi->nicks()) {
            my $nick = $cur->{nick};
            # Ignore our own nick.
            next if $nick eq $own_nick;
            # Ignore nicks configured to be ignored such as bots.
            next if nick_ignored($nick);
            push(@NICKNAMES_CACHE_SEARCH, $nick);
            $in_channel{$nick} = 1;
        }
        @NICKNAMES_CACHE_SEARCH = sort @NICKNAMES_CACHE_SEARCH;

        if (exists($NICKNAMES_CACHE{$wi->{name}})) {
            # We use the populated cache so frequent and active users in
            # channel come before those idling there. e.g. In a channel
            # where @barryp talks more often, it will come before
            # @barry-m.  We also want to make sure users are still in
            # channel for those still in the cache.
            foreach my $nick (reverse @{$NICKNAMES_CACHE{$wi->{name}}}) {
                # Skip over if nick is already first in completion list.
                if (@NICKNAMES_CACHE_SEARCH && $nick eq $NICKNAMES_CACHE_SEARCH[0]) {
                    next;
                }
                # Only add to completion list if user/nick is online and
                # in channel.
                elsif ($in_channel{$nick}) {
                    unshift(@NICKNAMES_CACHE_SEARCH, $nick);
                }
            }
        }

        return unless @NICKNAMES_CACHE_SEARCH;
        $NICKNAMES_CACHE_SEARCH_ENABLED = 1;
        $NICKNAMES_CACHE_SEARCH_TARGET = $wi->{name};
        $NICKNAMES_CACHE_INDEX = 0;
    }

    return unless @NICKNAMES_CACHE_SEARCH;
    if ($NICKNAMES_CACHE_INDEX > $#NICKNAMES_CACHE_SEARCH) {
        $NICKNAMES_CACHE_INDEX = 0;
    }

    my $nickname = $NICKNAMES_CACHE_SEARCH[$NICKNAMES_CACHE_INDEX];
    $NICKNAMES_CACHE_INDEX += 1;
    if ($NICKNAMES_CACHE_INDEX > $#NICKNAMES_CACHE_SEARCH) {
        # Cycle back to the start.
        $NICKNAMES_CACHE_INDEX = 0;
    }

    if ($nickname) {
        # Save input text.
        my $input = Irssi::parse_special('$L');
        my $compl_char = Irssi::settings_get_str('completion_char');
        # Remove any existing nickname and insert one from the cache.
        my $msgid = "";
        if ($input =~ s/^($INPUT_PREFIX_RE\s*)//) {
            $msgid = $1;
            $msgid .= " " if $msgid !~ /\s$/;
        }
        $input =~ s/^\@\S+\Q${compl_char}\E //;
        Irssi::gui_input_set_pos(0);
        Irssi::gui_input_set("${msgid}\@${nickname}${compl_char} ${input}");
    }
}
Irssi::command_bind('nicknames_search', 'cmd_nicknames_search');

sub signal_gui_key_pressed_nicks {
    my ($key) = @_;

    # If search mode is not active, only intercept Ctrl+C when an @ prefix is present (and not @@)
    if (! $NICKNAMES_CACHE_SEARCH_ENABLED) {
        return unless $key == $KEY_CTRL_C;
        my $input = Irssi::parse_special('$L');
        return unless $input =~ /^(?:$INPUT_PREFIX_RE\s+)?\@(?!\@)/;
    }

    my $server = Irssi::active_server();
    return unless chatnet_enabled($server);

    if (($key == $KEY_RET) || ($key == $KEY_CTRL_U)) {
        $NICKNAMES_CACHE_INDEX = 0;
        $NICKNAMES_CACHE_SEARCH_ENABLED = 0;
        @NICKNAMES_CACHE_SEARCH = ();
    }

    # Cancel/abort, so remove current nickname.
    elsif ($key == $KEY_CTRL_C) {
        my $input = Irssi::parse_special('$L');

        # Remove the Ctrl+C character (ASCII 3).
        $input =~ s/\x03//g;

        my $compl_char = Irssi::settings_get_str('completion_char');
        my $pos = 0;

        # Preserve any leading @@thread ID if present
        my $msgid = "";
        if ($input =~ s/^($INPUT_PREFIX_RE\s*)//) {
            $msgid = $1;
            $msgid .= " " if $msgid !~ /\s$/;
        }

        # Remove @nick prefix (supports bare '@', '@ ', '@nick', '@nick:', '@nick: ')
        if ($input =~ s/^(\@(?!\@)\S*\s*)//) {
            $pos = Irssi::gui_input_get_pos() - length($1);
        }

        $input = "${msgid}${input}";

        # We also want to move the input position back one for Ctrl+C char.
        $pos = $pos > 0 ? $pos - 1 : 0;

        # Replace the text in the input box with our modified version,
        # then move cursor position to where it was without the
        # current nickname.
        Irssi::gui_input_set($input);
        Irssi::gui_input_set_pos($pos);

        $NICKNAMES_CACHE_INDEX = 0;
        $NICKNAMES_CACHE_SEARCH_ENABLED = 0;
        @NICKNAMES_CACHE_SEARCH = ();
    }
}
Irssi::signal_add_last('gui key pressed', 'signal_gui_key_pressed_nicks');


#==============================================================================

# The replied cache keeps an index of messages/thread IDs that we've
# replied to then when others reply to those, it will insert our nick
# so that any further replies to these threads will be hilighted.


Irssi::settings_add_int('matterircd_complete', 'matterircd_complete_replied_cache_size', 32);

my %REPLIED_CACHE;
my %REPLIED_SET;
sub cmd_matterircd_complete_replied_cache_dump {
    my ($data, $server, $wi) = @_;

    return unless chatnet_enabled($server);
    if (not $data) {
        return unless ref $wi and ($wi->{type} eq 'CHANNEL' or $wi->{type} eq 'QUERY');
    }

    my $channel = $data ? $data : $wi->{name};
    # Remove leading and trailing whitespace.
    $channel =~ tr/ \t//d;

    _wi_print($wi, "${channel}: Replied cache");

    if ((not exists($REPLIED_CACHE{$channel})) || (scalar @{$REPLIED_CACHE{$channel}} == 0)) {
        _wi_print($wi, "${channel}: Empty");
        return;
    }

    foreach my $threadid (@{$REPLIED_CACHE{$channel}}) {
        my $color = resolve_thread_color($threadid, $channel);
        my $color_end = ($color ne '') ? "\x0f" : "";
        _wi_print($wi, "${channel}: ${color}${threadid}${color_end}");
    }
    _wi_print($wi, "${channel}: Total: " . scalar @{$REPLIED_CACHE{$channel}});
}
Irssi::command_bind('matterircd_complete_replied_cache_dump', 'cmd_matterircd_complete_replied_cache_dump');

my $REPLIED_CACHE_STATS = 0;
sub cmd_matterircd_complete_replied_cache_clear {
    my ($data, $server, $wi) = @_;

    my $channel;
    my @msgids = ();
    my @args = ();
    if (defined $data && length $data) {
        @args = split(/\s+/, $data);
    }

    if (scalar(@args) == 0 || $args[0] eq '*') {
        %REPLIED_CACHE = ();
        %REPLIED_SET = ();
        stats_increment(\$REPLIED_CACHE_STATS);
        $CACHE_DIRTY = 1;
        _wi_print($wi, "matterircd_complete replied cache cleared");
        return;
    }

    if (exists($REPLIED_CACHE{$args[0]}) || exists($REPLIED_CACHE{"#${args[0]}"})) {
        $channel = shift(@args);
        if (rindex($channel, "#", 0) == -1) {
            $channel = "#${channel}";
        }
    } elsif ($wi->{name}) {
        $channel = $wi->{name};
    } else {
        return;
    }
    @msgids = @args;

    if (scalar(@msgids) > 0) {
        foreach my $id (@msgids) {
            $id =~ s/^(?:$QUOTE_PREFIX_RE)?\@\@//;
            # Strip trailing ellipsis if copied from scrollback or statusbar
            $id =~ s/(?:…|\.\.\.)$//;

            if ($id eq '') {
                _wi_print($wi, "[matterircd_complete] Empty thread ID specified");
                next;
            }

            my %seen;
            my $has_dollar = (substr($id, 0, 1) eq '$') ? 1 : 0;
            my @matches = grep {
                my $m = $has_dollar
                    ? (rindex($_, $id, 0) == 0)
                    : (substr($_, 0, 1) eq '$' ? rindex($_, $id, 1) == 1 : rindex($_, $id, 0) == 0);
                $m && !$seen{$_}++;
            } @{$REPLIED_CACHE{$channel}};

            if (@matches > 1) {
                _wi_print($wi, "[matterircd_complete] Ambiguous thread ID prefix '${id}' (" . scalar(@matches) . " matches) in replied cache for ${channel}");
                next;
            }
            if (@matches == 0) {
                _wi_print($wi, "[matterircd_complete] No matching thread ID found for '${id}' in replied cache for ${channel}");
                next;
            }

            my $target_msgid = $matches[0];
            my $removed = 0;
            for (my $i = $#{$REPLIED_CACHE{$channel}}; $i >= 0; $i--) {
                if ($REPLIED_CACHE{$channel}[$i] eq $target_msgid) {
                    splice(@{$REPLIED_CACHE{$channel}}, $i, 1);
                    stats_increment(\$REPLIED_CACHE_STATS);
                    $removed++;
                }
            }
            if ($removed) {
                delete $REPLIED_SET{$channel}{$target_msgid} if exists $REPLIED_SET{$channel};
                $CACHE_DIRTY = 1;
                _wi_print($wi, "matterircd_complete replied cache removed ${target_msgid} from ${channel} cache");
            }
        }
    } else {
        @{$REPLIED_CACHE{$channel}} = ();
        delete $REPLIED_SET{$channel};
        stats_increment(\$REPLIED_CACHE_STATS);
        $CACHE_DIRTY = 1;
        _wi_print($wi, "matterircd_complete replied cache cleared for channel ${channel}");
    }
}
# Using _purge instead of _clear to avoid accidentally clearing on first tab-completion.
Irssi::command_bind('matterircd_complete_replied_cache_purge', 'cmd_matterircd_complete_replied_cache_clear');
# Intentionally to allow first tab-completion to be this.
Irssi::command_bind('matterircd_complete_cache_clear_replied', 'cmd_matterircd_complete_replied_cache_clear');

sub replied_cache_store {
    my ($target, $msgid, $cache_size) = @_;
    return 0 unless defined $msgid && $msgid ne '';

    my $arr = ($REPLIED_CACHE{$target} //= []);
    if (@$arr && $arr->[0] eq $msgid) {
        return 0;
    }

    unshift(@$arr, $msgid);
    my $set = ($REPLIED_SET{$target} //= {});
    if (exists $set->{$msgid}) {
        for my $i (1 .. $#$arr) {
            if ($arr->[$i] eq $msgid) {
                splice(@$arr, $i, 1);
                last;
            }
        }
    } else {
        $set->{$msgid} = 1;
    }

    if ($cache_size > 0 && @$arr > $cache_size) {
        my @evicted = splice(@$arr, $cache_size);
        delete $set->{$_} for @evicted;
    }

    stats_increment(\$REPLIED_CACHE_STATS);
    $CACHE_DIRTY = 1;
    return 1;
}

my $REPLIED_CACHE_CLEARED = 0;
Irssi::settings_add_bool('matterircd_complete', 'matterircd_complete_clear_replied_cache_on_away', 0);
sub signal_away_mode_changed {
    my ($server) = @_;

    return unless chatnet_enabled($server);

    # When you visit the web UI when marked away, it retriggers this
    # event. Let's avoid that.
    if (! $server->{usermode_away}) {
        $REPLIED_CACHE_CLEARED = 0;
    }

    if (Irssi::settings_get_bool('matterircd_complete_clear_replied_cache_on_away') && $server->{usermode_away} && (! $REPLIED_CACHE_CLEARED)) {
        %REPLIED_CACHE = ();
        %REPLIED_SET = ();
        $CACHE_DIRTY = 1;
        $REPLIED_CACHE_CLEARED = 1;
        Irssi::print("matterircd_complete replied cache cleared");
    }
}
Irssi::signal_add('away mode changed', 'signal_away_mode_changed');

sub signal_message_own_public_replied {
    my($server, $msg, $target) = @_;

    return unless chatnet_enabled($server);
    return unless $CFG_ADD_NICK_REPLIED && $CFG_REPLIED_CACHE_SIZE;
    return unless substr($msg, 0, 2) eq '@@';

    if ($msg !~ /^@@($THREAD_ID_ANY_RE)/) {
        return;
    }
    my $msgid = $1;
    $msgid =~ s/…\z//;

    replied_cache_store($target, $msgid, $CFG_REPLIED_CACHE_SIZE);
}
Irssi::signal_add('message own_public', 'signal_message_own_public_replied');

Irssi::settings_add_bool('matterircd_complete', 'matterircd_complete_add_nick_replied', 1);

# Track active typing states: $typing_states{server_tag}{channel_name}{nick} = timeout_tag
our %typing_states;
our %typing_threads;
# Track last time a typing ping was sent per target to avoid flooding
our %last_typing_sent;

sub _handle_incoming_message {
    my ($server, $msg, $nick, $address, $target, $is_public_or_act, $check_topic) = @_;

    return unless chatnet_enabled($server);

    my $server_tag = $server->{tag};
    my $has_typing = (%typing_states && defined $server_tag && exists $typing_states{$server_tag}) ? 1 : 0;
    if ($has_typing) {
        my $typing_target = $is_public_or_act ? $target : $nick;
        clear_typing($server_tag, lc($typing_target), $nick)
            if defined $typing_target && defined $nick;
    }

    if ($is_public_or_act && $CFG_NICK_CACHE_SIZE && defined $target && defined $nick && !nick_ignored($nick)) {
        if (cache_store(\@{$NICKNAMES_CACHE{$target}}, $nick, $CFG_NICK_CACHE_SIZE)) {
            stats_increment(\$NICKNAMES_CACHE_STATS);
        }
    }

    if ($check_topic && defined $msg && defined $target && substr($target, 0, 1) ne '#') {
        _check_action_topic_change($server, $msg, $nick, $target);
    }

    return if !defined($msg) || index($msg, '[') == -1;

    my $need_parse = $CFG_MSGTHREADID_CACHE_SIZE
        || ($is_public_or_act && (($CFG_ADD_NICK_REPLIED && $CFG_REPLIED_CACHE_SIZE) || $has_typing));
    return unless $need_parse;

    my ($msgid, $msgpostid, $srv_thread_color, $srv_post_color, $thread_is_short, $post_is_short, $is_legacy_arrow)
        = _parse_msgthreadid($msg);
    return unless defined $msgid;

    # If this message is a reply to a thread, also clear the dedicated @@thread window
    if ($is_public_or_act && !$is_legacy_arrow && $has_typing && defined $nick) {
        clear_typing($server_tag, "\@\@".lc($msgid), $nick);
    }

    _store_msgthreadid_cache(
        $server, $nick, $target, $msgid, $msgpostid,
        $srv_thread_color, $srv_post_color, $thread_is_short, $post_is_short
    );

    if ($is_public_or_act && !$is_legacy_arrow && $CFG_ADD_NICK_REPLIED && $CFG_REPLIED_CACHE_SIZE && defined $target && defined $nick) {
        if ($nick eq $server->{nick}) {
            replied_cache_store($target, $msgid, $CFG_REPLIED_CACHE_SIZE);
        } elsif ($REPLIED_SET{$target} && exists $REPLIED_SET{$target}{$msgid}) {
            # Add user's (or our own) nick for hilighting if not in
            # message and message not from us.
            my $own_nick = $server->{nick};
            if ($msg !~ /\@\Q$own_nick\E/) {
                if ($msg =~ /\(re (\@\S+): /) {
                    $msg =~ s/\(re (\@\S+): /(re \@$own_nick, $1: /;
                } else {
                    $msg .= " (🔔 \@$own_nick)";
                }
                Irssi::signal_continue($server, $msg, $nick, $address, $target);
            }
        }
    }
}

sub signal_incoming_public {
    _handle_incoming_message(@_[0..4], 1, 0);
}
sub signal_incoming_action_notice {
    _handle_incoming_message(@_[0..4], 1, 1);
}
sub signal_incoming_private {
    _handle_incoming_message(@_[0..4], 0, 1);
}
Irssi::signal_add('message irc action', 'signal_incoming_action_notice');
Irssi::signal_add('message irc notice', 'signal_incoming_action_notice');
Irssi::signal_add('message public',     'signal_incoming_public');
Irssi::signal_add('message private',    'signal_incoming_private');

#==============================================================================

# The reactions cache keeps commonly used reactions.


Irssi::settings_add_int('matterircd_complete', 'matterircd_complete_reactions_cache_size', 32);

# Default list of reactions. See https://raw.githubusercontent.com/github/gemoji/master/db/emoji.json
Irssi::settings_add_str('matterircd_complete', 'matterircd_complete_reactions', '+1 thumbsup laughing crossed_fingers pray wave rofl astonished cry eyes tada 100');

# Now convert the default set, re-splitting only when the setting changes.
my $REACTIONS_DEFAULT_RAW;
my @REACTIONS_DEFAULT;
sub default_reactions {
    if (!defined($REACTIONS_DEFAULT_RAW)) {
        $REACTIONS_DEFAULT_RAW = Irssi::settings_get_str('matterircd_complete_reactions');
        @REACTIONS_DEFAULT = split(' ', $REACTIONS_DEFAULT_RAW);
    }
    return @REACTIONS_DEFAULT;
}

my %REACTIONS_CACHE;
@{$REACTIONS_CACHE{'#'}} = ();

sub cmd_matterircd_complete_reactions_cache_dump {
    my ($data, $server, $wi) = @_;

    return unless chatnet_enabled($server);

    _wi_print($wi, "Reactions cache");

    my $count = 0;
    if (scalar @{$REACTIONS_CACHE{'#'}} == 0) {
        _wi_print($wi, "Empty cache");
    } else {
        foreach my $reaction (@{$REACTIONS_CACHE{'#'}}) {
            _wi_print($wi, "${reaction}");
            $count += 1;
        }
    }
    _wi_print($wi, "Default Reactions");
    foreach my $reaction (default_reactions()) {
        _wi_print($wi, "${reaction}");
        $count += 1;
    }
    _wi_print($wi, "Total: " . $count);
}
Irssi::command_bind('matterircd_complete_reactions_cache_dump', 'cmd_matterircd_complete_reactions_cache_dump');

my $REACTIONS_CACHE_STATS = 0;
sub signal_message_own_reactions {
    my($server, $msg, $target) = @_;

    return unless chatnet_enabled($server);
    my $cache_size = $CFG_REACTIONS_CACHE_SIZE;
    return unless $cache_size;
    return unless substr($msg, 0, 2) eq '@@';

    if ($msg !~ /^@@($THREAD_ID_ANY_RE)\s*\+:(.*):\s*/) {
        return;
    }
    my $reaction = $2;

    # https://github.com/github/gemoji/pull/280
    $reaction =~ s/^rolling_on_the_floor_laughing\z/rofl/;
    $reaction =~ s/^lol\z/laughing/;

    if (cache_store(\@{$REACTIONS_CACHE{'#'}}, $reaction, $cache_size)) {
        stats_increment(\$REACTIONS_CACHE_STATS);
        $CACHE_DIRTY = 1;
    }
}
Irssi::signal_add('message own_public', 'signal_message_own_reactions');
Irssi::signal_add('message own_private', 'signal_message_own_reactions');

sub signal_complete_word_reaction {
    my ($complist, $window, $word, $linestart, $want_space) = @_;

    return unless chatnet_enabled($window->{active_server});
    return unless $CFG_MSGTHREADID_CACHE_SIZE;
    return if (substr($word, 0, 1) eq '+' and substr($word, 0, 2) ne '+:');
    return unless $window->{active} and ($window->{active}->{type} eq 'CHANNEL' || $window->{active}->{type} eq 'QUERY');

    if (substr($word, 0, 2) eq '+:') {
        $word = substr($word, 2);
    }

    my %seen;
    my @reactions_cache = grep { !$seen{$_}++ } (@{$REACTIONS_CACHE{'#'}}, default_reactions());
    foreach my $reaction (@reactions_cache) {
        if (rindex($reaction, $word, 0) == 0) {
            push(@$complist, "+:${reaction}:");
        }
    }
}
Irssi::signal_add_last('complete word', 'signal_complete_word_reaction');


#==============================================================================

# +typing - IRCv3 message tags
#
# /statusbar window add -alignment right matterircd_typing
# /save

Irssi::settings_add_bool('matterircd_complete', 'matterircd_complete_typing_window_activity', 1);

# Register the statusbar item
Irssi::statusbar_item_register('matterircd_typing', '$0', 'sb_matterircd_typing');

sub _is_active_window_target {
    my ($server_tag, $lc_target) = @_;
    return 0 unless defined $server_tag && defined $lc_target;
    my $win = Irssi::active_win();
    return 0 unless $win && $win->{active_server} && $win->{active};
    my $win_tag  = $win->{active_server}{tag};
    my $win_name = $win->{active}{name};
    return (defined $win_tag && $win_tag eq $server_tag
        && defined $win_name && lc($win_name) eq $lc_target) ? 1 : 0;
}

# Renders the status bar item dynamically
sub sb_matterircd_typing {
    my ($item, $get_size_only) = @_;
    my $window = Irssi::active_win();

    # Must have an active window, server, and active target
    return $item->default_handler($get_size_only, '', '', 1)
        unless $window && $window->{active_server} && $window->{active};

    my $server = $window->{active_server};

    # Restrict to configured chatnets
    return $item->default_handler($get_size_only, '', '', 1)
        unless chatnet_enabled($server);

    my $server_tag = $server->{tag};
    my $target     = lc($window->{active}->{name});

    if ($typing_states{$server_tag} && exists $typing_states{$server_tag}{$target}) {
        my $len = $CFG_SHORTEN_LEN;
        $len = 5 if !defined($len) || $len < 0;

        my $reply_prefix = $CFG_OVERRIDE_REPLY_PREFIX;

        my @typists;
        my @threads;
        my %thread_nicks;
        for my $nick (sort keys %{$typing_states{$server_tag}{$target}}) {
            my $tid = $typing_threads{$server_tag} && $typing_threads{$server_tag}{$target} ? $typing_threads{$server_tag}{$target}{$nick} : undef;
            if (defined $tid && $tid ne '' && $target !~ /^@@/) {
                push(@threads, $tid) unless exists $thread_nicks{$tid};
                push(@{$thread_nicks{$tid}}, $nick);
            } else {
                push(@typists, $nick);
            }
        }

        for my $tid (@threads) {
            my $nicks = join(",", @{$thread_nicks{$tid}});
            my $short = shorten_thread_id($tid, $len);
            (my $safe_short = $short) =~ s/\$/\$\$/g;
            my $color = thread_color_format($tid, $window->{active}->{name});
            push(@typists, "${nicks} %N${color}[${reply_prefix}${safe_short}]%n%G");
        }

        if (@typists) {
            my $text = "%Gtyping: " . join(", ", @typists);
            return $item->default_handler($get_size_only, "{sb $text%n}", '', 1);
        }
    }

    # Reverted to 1 so Irssi natively hides the empty space
    $item->default_handler($get_size_only, '', '', 1);
}

our %typing_window_activity_promoted;

sub _typing_window_activity_set {
    my ($server_tag, $target, $server) = @_;
    return unless $CFG_TYPING_WINDOW_ACTIVITY;
    return if exists $typing_window_activity_promoted{$server_tag}
           && $typing_window_activity_promoted{$server_tag}{$target};

    $server //= Irssi::server_find_tag($server_tag);
    return unless $server;

    my $wi = $server->window_item_find($target);
    return unless $wi && $wi->{window};

    my $win = $wi->{window};
    my $active_win = Irssi::active_win();

    # Only notify for inactive/background windows
    if (!$active_win || $win->{refnum} != $active_win->{refnum}) {
        # Only set if there is no existing unread activity (data_level 0)
        if ($win->{data_level} == 0) {
            $win->activity(1);
            $typing_window_activity_promoted{$server_tag}{$target} = 1;
        }
    }
}

sub _typing_window_activity_clear {
    my ($server_tag, $target) = @_;

    my $promoted = exists $typing_window_activity_promoted{$server_tag}
        ? delete $typing_window_activity_promoted{$server_tag}{$target}
        : undef;
    delete $typing_window_activity_promoted{$server_tag}
        if exists $typing_window_activity_promoted{$server_tag} && !keys %{$typing_window_activity_promoted{$server_tag}};

    # Only reset activity if this script explicitly set it and no real message arrived
    return unless $promoted;

    my $server = Irssi::server_find_tag($server_tag);
    my $win;
    if ($server) {
        my $wi = $server->window_item_find($target);
        $win = $wi->{window} if $wi;
    } else {
        $win = Irssi::window_find_item($target);
    }

    return unless $win;

    my $active_win = Irssi::active_win();
    if (!$active_win || $win->{refnum} != $active_win->{refnum}) {
        if ($win->{data_level} == 1) {
            $win->activity(0);
        }
    }
}

sub _typing_timeout {
    my ($args) = @_;
    my ($server_tag, $target, $nick) = @$args;
    # This one-shot timeout has fired and is gone, don't timeout_remove() it.
    delete $typing_states{$server_tag}{$target}{$nick}
        if exists $typing_states{$server_tag} && exists $typing_states{$server_tag}{$target};
    clear_typing($server_tag, $target, $nick, 1);
}

# Sets a user as actively typing
sub set_typing {
    my ($server_tag, $target, $nick, $thread_id, $server) = @_;

    # Clear existing timeout if they just sent another active ping
    if (exists $typing_states{$server_tag} &&
        exists $typing_states{$server_tag}{$target} &&
        exists $typing_states{$server_tag}{$target}{$nick}) {
        Irssi::timeout_remove($typing_states{$server_tag}{$target}{$nick});
    }

    if (defined $thread_id && $thread_id ne '') {
        $typing_threads{$server_tag}{$target}{$nick} = $thread_id;
    } elsif (exists $typing_threads{$server_tag} && exists $typing_threads{$server_tag}{$target}) {
        delete $typing_threads{$server_tag}{$target}{$nick};
    }

    # Set new timeout for 6 seconds (IRCv3 spec) using a static callback to avoid
    # allocating a fresh closure CV on every typing ping.
    $typing_states{$server_tag}{$target}{$nick} = Irssi::timeout_add_once(
        6000, \&_typing_timeout, [$server_tag, $target, $nick]
    );

    _typing_window_activity_set($server_tag, $target, $server);

    Irssi::statusbar_items_redraw('matterircd_typing')
        if _is_active_window_target($server_tag, $target);
}

# Clears the typing state for a user
sub clear_typing {
    my ($server_tag, $target, $nick, $from_timeout) = @_;

    my $has_state  = exists $typing_states{$server_tag}  && exists $typing_states{$server_tag}{$target};
    my $has_thread = exists $typing_threads{$server_tag} && exists $typing_threads{$server_tag}{$target};
    return unless $has_state || $has_thread;

    my $removed = $from_timeout ? 1 : 0;
    if ($has_state && exists $typing_states{$server_tag}{$target}{$nick}) {
        Irssi::timeout_remove($typing_states{$server_tag}{$target}{$nick});
        delete $typing_states{$server_tag}{$target}{$nick};
        $removed = 1;
    }

    if ($has_thread && exists $typing_threads{$server_tag}{$target}{$nick}) {
        delete $typing_threads{$server_tag}{$target}{$nick};
        $removed = 1;
    }

    return unless $removed;

    # Clean up empty hashes without autovivifying missing levels
    if (!$has_state || keys %{$typing_states{$server_tag}{$target}} == 0) {
        if ($has_state) {
            delete $typing_states{$server_tag}{$target};
            delete $typing_states{$server_tag} if keys %{$typing_states{$server_tag}} == 0;
        }
        if ($has_thread) {
            delete $typing_threads{$server_tag}{$target};
            delete $typing_threads{$server_tag} if keys %{$typing_threads{$server_tag}} == 0;
        }

        _typing_window_activity_clear($server_tag, $target);
    }

    Irssi::statusbar_items_redraw('matterircd_typing')
        if _is_active_window_target($server_tag, $target);
}

# Hook 1: Request capability on connect via raw socket
Irssi::signal_add('server connected', sub {
    my ($server) = @_;

    # Restrict to configured chatnets
    return unless chatnet_enabled($server);

    # We use send_raw because cap_toggle is not exposed in the Perl API.
    # Our updated matterircd safely processes this late CAP REQ.
    $server->send_raw("CAP REQ :message-tags");
});

# Hook 2: Intercept the TAGMSG
Irssi::signal_add_first('server event tags', sub {
    my ($server, $data, $nick, $address, $tags) = @_;

    # Fast prefix check before crossing Irssi XS in chatnet_enabled() or lowercasing $data
    return if !defined($data) || !defined($tags) || lc(substr($data, 0, 6)) ne 'tagmsg';
    return if index($tags, '+typing=') == -1 && index(lc($tags), '+typing=') == -1;

    # Restrict to configured chatnets
    return unless chatnet_enabled($server);

    # data format: "TAGMSG #channel" or "TAGMSG my_nick"
    return unless $data =~ /^TAGMSG\s+(.+)$/i;
    my $target = lc($1);
    $target = lc($nick) if $target eq lc($server->{nick});

    # Parse the IRCv3 tags (case-insensitive)
    if ($tags =~ /(?:^|;)\+typing=(active|paused|done)(?:;|$)/i) {
        my $status = lc($1);
        my $thread_id = '';

        if ($tags =~ /(?:^|;)\+(?:draft\/)?thread=(?:@@)?($THREAD_ID_ANY_RE)(?:;|$)/i) {
            $thread_id = $1;
        }

        my $server_tag = $server->{tag};
        if ($status eq 'active') {
            set_typing($server_tag, $target, $nick, $thread_id, $server);
            if ($thread_id ne '') {
                set_typing($server_tag, lc("\@\@$thread_id"), $nick, $thread_id, $server);
            }
        } else {
            my $current_tid = ($typing_threads{$server_tag} && $typing_threads{$server_tag}{$target} ? $typing_threads{$server_tag}{$target}{$nick} : undef) // '';

            # Only clear the channel indicator if untagged or matching the current thread
            if ($thread_id eq '' || $thread_id eq $current_tid) {
                clear_typing($server_tag, $target, $nick);
            }

            # Clear the dedicated thread window independently
            my $tid_to_clear = $thread_id ne '' ? $thread_id : $current_tid;
            if ($tid_to_clear ne '') {
                clear_typing($server_tag, lc("\@\@$tid_to_clear"), $nick);
            }
        }
    }

    # Don't stop here to allow TAGMSGs to flow down to IRC clients connected via irssi PROXY
    # Irssi::signal_stop();
});

# Silence unknown command TAGMSG warnings without breaking signal flow
Irssi::signal_add('default event', sub {
    my ($server, $data, $nick, $address) = @_;

    # Fast prefix check before crossing Irssi XS in chatnet_enabled() or lowercasing $data
    return if !defined($data) || lc(substr($data, 0, 6)) ne 'tagmsg';
    return unless chatnet_enabled($server);

    if ($data =~ /^TAGMSG\b/i) {
        Irssi::signal_stop();
    }
});

Irssi::settings_add_bool('matterircd_complete', 'matterircd_send_typing', 0);

# State tracking for shortcut prefixes (Escape/Alt sequences and Ctrl+X)
my $in_esc_seq    = 0;
my $ctrl_x_prefix = 0;

# Hook every keypress in Irssi's input line
Irssi::signal_add('gui key pressed', sub {
    my ($key) = @_;

    # Check if sending typing notifications is enabled
    return unless $CFG_SEND_TYPING;

    # Filter out Alt/Meta/Escape sequences (e.g. Alt+1..9, Esc+1..9, arrows)
    if ($key == 27) {
        $in_esc_seq = 1;
        return;
    }
    if ($in_esc_seq) {
        if ($key == 91 || $key == 79) { # CSI / SS3 bracket ('[' or 'O')
            $in_esc_seq = 2;
            return;
        }
        if ($in_esc_seq == 2) {
            $in_esc_seq = 0 if ($key >= 64 && $key <= 126 && $key != 91);
            return;
        }
        $in_esc_seq = 0;
        return;
    }

    # Filter out Ctrl+X window-switch combos (^X followed by window number)
    if ($key == 24) { # ASCII 24 = Ctrl+X
        $ctrl_x_prefix = 1;
        return;
    }
    if ($ctrl_x_prefix) {
        $ctrl_x_prefix = 0;
        return;
    }

    # Ignore non-printable/control characters (Enter, Backspace, Tab, etc.)
    return if $key < 32 || $key > 126;

    my $window = Irssi::active_win();
    return unless $window && $window->{active_server} && $window->{active};

    my $server = $window->{active_server};
    return unless $server->{connected};

    # Restrict to configured chatnets
    return unless chatnet_enabled($server);

    my $target = $window->{active}->{name};
    # Ignore local/virtual channels (e.g. &messages)
    return unless $target && substr($target, 0, 1) ne '&';
    # Matrix, Slack, MSTeams, and Rocket.Chat only support per-channel/DM typing, not per-thread
    my $target_is_thread = substr($target, 0, 2) eq '@@' ? 1 : 0;
    return if $target_is_thread && $target =~ /^@@(?:\$|[0-9A-Za-z\-_\.\+\/]{43}\z|[0-9a-v]{34,80}\z|[0-9A-Za-z]{17}\z|[0-9a-v]{16}\z)/i;

    # Ignore when typing Irssi slash commands (e.g. /win 1, /join)
    my $input_line = Irssi::parse_special('$L') // '';
    my $c0 = substr($input_line, 0, 1);
    return if ($key == 47 && $input_line eq '') || ($c0 eq '/' && substr($input_line, 1, 1) ne '/');

    my $thread = '';
    if ($input_line eq '' || $c0 eq '@' || $c0 eq '>' || $c0 eq '+' || $c0 eq '-') {
        my $char = chr($key);

        # Do not leak typing when entering @, @@, or >[<N><l|w|c>]@@ prefix
        return if ($char eq '@' || $char eq '>') && $input_line eq '';
        return if $char eq '@' && ($input_line eq '@' || $input_line =~ /^$QUOTE_PREFIX_RE\@?$/);
        return if ($char =~ /[1-9]/ && $input_line eq '>')
               || ($char =~ /[0-9lLwWcC]/ && $input_line =~ /^>[1-9][0-9]*$/);

        # Do not emit while entering a thread/quote ID or its trailing separator.
        return if $input_line =~ /^(?:$QUOTE_PREFIX_RE)?@@\S*$/;

        # Ignore when typing reactions (e.g. @@<id> +:+1: or @@<id> +:thumbsup:)
        return if ($char eq '+' || $char eq '-') && ($input_line =~ /^@@\S+\s+$/ || ($target_is_thread && $input_line eq ''));
        return if $input_line =~ /^@@\S+\s+[+-](?::|$)/;
        return if $target_is_thread && $input_line =~ /^[+-](?::|$)/;

        # Do not emit while entering >[<N><l|w|c>]@ or >[<N><l|w|c>]@@<id> after @@<thread_id>
        return if $char eq '>' && $input_line =~ /^@@\S+\s+$/;
        return if $char eq '@' && $input_line =~ /^@@\S+\s+$QUOTE_PREFIX_RE\@?$/;
        return if ($char =~ /[1-9]/ && $input_line =~ /^@@\S+\s+>$/)
               || ($char =~ /[0-9lLwWcC]/ && $input_line =~ /^@@\S+\s+>[1-9][0-9]*$/);
        return if $input_line =~ /^@@\S+\s+$QUOTE_PREFIX_RE(?:\@|\@\@\S*)$/;

        # If replying to a thread inline, retain its ID alongside the channel/DM target
        if (substr($input_line, 0, 2) eq '@@') {
            if ($input_line =~ /^@@($THREAD_ID_PARTIAL_RE)/) {
                my $full_id = msgthreadid_find($target, $1);
                if (!$full_id && $1 =~ $THREAD_ID_ANY_FULL_RE) {
                    $full_id = $1;
                }

                return unless $full_id;

                # Matrix ($-prefixed or bare 43-char), Slack (34-80 char), MSTeams (16-char), and Rocket.Chat (17-char) only support per-channel/DM typing, not per-thread
                return if substr($full_id, 0, 1) eq '$' || $full_id =~ /^(?:[0-9A-Za-z\-_\.\+\/]{43}|[0-9a-v]{34,80}|[0-9A-Za-z]{17}|[0-9a-v]{16})\z/;

                $thread = "\@\@${full_id}";
            } else {
                # Still typing or completing @@ prefix; do not broadcast to channel
                return;
            }
        }
    }

    my $server_tag = $server->{tag};
    my $now = time();
    my $debounce_key = $thread ne '' ? "${target}/${thread}" : $target;
    my $sent = ($last_typing_sent{$server_tag} //= {});

    # Only send at most once every 4 seconds per target (channel or @@thread)
    return if exists $sent->{$debounce_key}
           && ($now - $sent->{$debounce_key} < 4);

    # Lazily prune expired debounce timestamps so aborted thread replies never
    # accumulate unboundedly across long-running sessions.
    if (keys %$sent > 16) {
        for my $k (keys %$sent) {
            delete $sent->{$k} if $now - $sent->{$k} >= 4;
        }
    }

    $sent->{$debounce_key} = $now;

    # Send IRCv3 TAGMSG directly over the raw connection
    if ($thread ne '') {
        $server->send_raw("\@+typing=active TAGMSG $target $thread");
    } else {
        $server->send_raw("\@+typing=active TAGMSG $target");
    }
});

Irssi::signal_add('send text', sub {
    my ($line, $server, $witem) = @_;
    return unless $server && $witem;

    my $server_tag = $server->{tag};
    return unless exists $last_typing_sent{$server_tag};

    delete $last_typing_sent{$server_tag}{$witem->{name}};

    # Also clear debounce timer for the thread if sending an inline reply
    if (substr($line, 0, 2) eq '@@' && $line =~ /^@@($THREAD_ID_PARTIAL_RE)/) {
        my $full_id = msgthreadid_find($witem->{name}, $1);
        if (!$full_id && $1 =~ $THREAD_ID_ANY_FULL_RE) {
            $full_id = $1;
        }

        if ($full_id) {
            delete $last_typing_sent{$server_tag}{"\@\@${full_id}"};
            delete $last_typing_sent{$server_tag}{$witem->{name} . "/\@\@${full_id}"};
        }
    }
});


#==============================================================================

# Show padlock emoji for private channels

# Custom hash to track private channels safely, bypassing Irssi's internal state
our %matterircd_priv_chans;

Irssi::statusbar_item_register('matterircd_private', '$0', 'sb_matterircd_private');

sub sb_matterircd_private {
    my ($item, $get_size_only) = @_;
    my $window = Irssi::active_win();

    # Must have an active window and server
    return $item->default_handler($get_size_only, '', '', 1)
        unless $window && $window->{active} && $window->{active_server};

    my $server = $window->{active_server};

    # Restrict to configured chatnets
    return $item->default_handler($get_size_only, '', '', 1)
        unless chatnet_enabled($server);

    my $win_type = $window->{active}->{type};

    # Direct Messages / Queries are always private
    if ($win_type eq 'QUERY') {
        return $item->default_handler($get_size_only, '{sb 🔒}', '', 1);
    }

    # Channels (check internal memory, then fallback hash)
    if ($win_type eq 'CHANNEL') {
        my $active        = $window->{active};
        my $internal_mode = defined($active->{mode}) ? $active->{mode} : "";

        if ($internal_mode =~ /[sp]/i
            || (exists $matterircd_priv_chans{$server->{tag}} && $matterircd_priv_chans{$server->{tag}}{lc($active->{name})})) {
            return $item->default_handler($get_size_only, '{sb 🔒}', '', 1);
        }
    }

    # Default fallback: Public or unhandled window types
    $item->default_handler($get_size_only, '', '', 1);
}

Irssi::settings_add_bool('matterircd_complete', 'matterircd_request_channel_mode', 1);

# Explicitly request the mode on join/sync if we don't already have it
sub request_channel_mode {
    my ($channel) = @_;
    return unless $channel;

    my $server = $channel->{server};
    return unless $server;

    # Restrict to configured chatnets
    return unless chatnet_enabled($server);

    # Check if mode requesting is enabled
    return unless Irssi::settings_get_bool('matterircd_request_channel_mode');

    my $target = lc($channel->{name});
    my $internal_mode = defined $channel->{mode} ? $channel->{mode} : "";

    # Only query if Irssi has no mode AND we haven't already recorded this channel's state
    if ($internal_mode eq "" && !(exists $matterircd_priv_chans{$server->{tag}} && exists $matterircd_priv_chans{$server->{tag}}{$target})) {
        $server->send_raw("MODE " . $channel->{name});
    }
}
Irssi::signal_add('channel sync', 'request_channel_mode');

# Intercept the raw 324 RPL_CHANNELMODEIS numeric directly from the server
Irssi::signal_add('event 324', sub {
    my ($server, $data) = @_;

    # Restrict to configured chatnets
    return unless chatnet_enabled($server);

    # $data looks like: "hloeung #is-private +pi"
    my ($nick, $channel, $modes) = split(/\s+/, $data, 3);
    return unless $channel;

    $modes = "" unless defined $modes;

    my $lc_channel = lc($channel);
    # Store 1 for private, 0 for public (maintains the key in the hash)
    if ($modes =~ /[sp]/i) {
        $matterircd_priv_chans{$server->{tag}}{$lc_channel} = 1;
    } else {
        $matterircd_priv_chans{$server->{tag}}{$lc_channel} = 0;
    }

    Irssi::statusbar_items_redraw('matterircd_private')
        if _is_active_window_target($server->{tag}, $lc_channel);
});

Irssi::signal_add('channel destroyed', sub {
    my ($channel) = @_;
    return unless $channel && $channel->{server};
    my $tag = $channel->{server}{tag};
    return unless defined $tag && exists $matterircd_priv_chans{$tag};
    delete $matterircd_priv_chans{$tag}{lc($channel->{name})};
    delete $matterircd_priv_chans{$tag} unless keys %{$matterircd_priv_chans{$tag}};
});

# Redraw if a channel's modes change while we are looking at it
Irssi::signal_add('channel mode changed', sub {
    my ($channel) = @_;
    my $window = Irssi::active_win();

    if ($window && $window->{active} &&
        $window->{active}->{type} eq 'CHANNEL' &&
        $window->{active}->{name} eq $channel->{name}) {
        Irssi::statusbar_items_redraw('matterircd_private');
    }
});

# Initialization (Runs once when the script loads/reloads)
foreach my $channel (Irssi::channels()) {
    # This safely ignores networks we don't care about, checks internal memory,
    # and only sends MODE if we genuinely don't know the state yet.
    request_channel_mode($channel);
}

# Ensure the UI redraws immediately after initialization
Irssi::statusbar_items_redraw('matterircd_private');


#==============================================================================

# Track and display topics/headers in DM (Query) windows
#
# Ensure topic bar stays visible in queries:
#   /statusbar topic visible always
#
# Add item to statusbar:
#   /statusbar topic add -alignment left -priority 100 matterircd_dm_topic
#   /save

our %DM_TOPIC_CACHE;

sub get_cached_dm_topic {
    my ($server, $target) = @_;
    return '' unless $server && $target;

    my $t   = lc($target);
    my $tag = lc($server->{tag} // '');
    my $net = lc($server->{chatnet} // '');

    return $DM_TOPIC_CACHE{$tag}{$t} if $tag ne '' && exists $DM_TOPIC_CACHE{$tag} && exists $DM_TOPIC_CACHE{$tag}{$t};
    return $DM_TOPIC_CACHE{$net}{$t} if $net ne '' && exists $DM_TOPIC_CACHE{$net} && exists $DM_TOPIC_CACHE{$net}{$t};

    return '';
}

sub set_cached_dm_topic {
    my ($server, $target, $topic) = @_;
    return unless $server && $target;

    my $t   = lc($target);
    my $tag = lc($server->{tag} // '');
    my $net = lc($server->{chatnet} // '');
    my $changed = 0;

    for my $scope ($tag, ($net ne $tag ? $net : ())) {
        next if $scope eq '';
        if (!defined($topic) || $topic eq '') {
            if (exists $DM_TOPIC_CACHE{$scope} && exists $DM_TOPIC_CACHE{$scope}{$t}) {
                delete $DM_TOPIC_CACHE{$scope}{$t};
                delete $DM_TOPIC_CACHE{$scope} unless keys %{$DM_TOPIC_CACHE{$scope}};
                $changed = 1;
            }
        } else {
            if (!exists $DM_TOPIC_CACHE{$scope} || !defined($DM_TOPIC_CACHE{$scope}{$t}) || $DM_TOPIC_CACHE{$scope}{$t} ne $topic) {
                $DM_TOPIC_CACHE{$scope}{$t} = $topic;
                $changed = 1;
            }
        }
    }

    $CACHE_DIRTY = 1 if $changed;
}

Irssi::statusbar_item_register('matterircd_dm_topic', '$0', 'sb_matterircd_dm_topic');

sub sb_matterircd_dm_topic {
    my ($item, $get_size_only) = @_;
    my $window = Irssi::active_win();

    return $item->default_handler($get_size_only, '', '', 1)
        unless $window && $window->{active} && $window->{active_server};

    my $server = $window->{active_server};
    return $item->default_handler($get_size_only, '', '', 1) unless chatnet_enabled($server);

    my $win_item = $window->{active};

    if ($win_item->{type} eq 'QUERY') {
        my $topic = get_cached_dm_topic($server, $win_item->{name});
        if (length($topic)) {
            $topic = hex_to_ansi($topic);
            $topic = strikethrough_to_ansi($topic);
            $topic =~ s/%/%%/g if index($topic, '%') != -1;
            # Prepend a leading space to separate from the window/server info
            return $item->default_handler($get_size_only, " $topic", '', 1);
        }
    }

    $item->default_handler($get_size_only, '', '', 1);
}

sub cmd_matterircd_complete_dm_topic_dump {
    my ($data, $server, $wi) = @_;

    _wi_print($wi, "DM Topic Cache Dump:");
    foreach my $tag (sort keys %DM_TOPIC_CACHE) {
        foreach my $target (sort keys %{$DM_TOPIC_CACHE{$tag}}) {
            _wi_print($wi, "  [${tag}] ${target} => $DM_TOPIC_CACHE{$tag}{$target}");
        }
    }
}
Irssi::command_bind('matterircd_complete_dm_topic_dump', 'cmd_matterircd_complete_dm_topic_dump');

sub _check_action_topic_change {
    my ($server, $msg, $nick, $target) = @_;

    my $c0 = lc(substr($msg, 0, 1));
    return if $c0 ne 'u' && $c0 ne 'c' && $c0 ne 'r';

    my $topic = undef;

    if ($c0 eq 'u' && $msg =~ /^updated (?:the )?(?:channel )?(?:topic|header) (?:from: .*? )?to:\s*(.*)$/si) {
        $topic = $1;
    } elsif ($msg =~ /^(?:cleared|removed) (?:the )?(?:channel )?(?:topic|header)/si) {
        $topic = '';
    }

    if (defined $topic) {
        my $my_nick = $server->{nick} // '';
        my $target_key = (lc($target) eq lc($my_nick)) ? lc($nick) : lc($target);

        set_cached_dm_topic($server, $target_key, $topic);
        Irssi::statusbar_items_redraw('matterircd_dm_topic')
            if _is_active_window_target($server->{tag}, $target_key);
    }
}

Irssi::signal_add_first('message topic', sub {
    my ($server, $channel, $topic, $nick, $address) = @_;

    return unless chatnet_enabled($server);
    return unless defined $topic;

    my $changed = 0;
    if (index($topic, "\x04") != -1) {
        $topic = hex_to_ansi($topic);
        $changed = 1;
    }
    if (index($topic, "\x1e") != -1) {
        $topic = strikethrough_to_ansi($topic);
        $changed = 1;
    }

    Irssi::signal_continue($server, $channel, $topic, $nick, $address) if $changed;
});

Irssi::signal_add('event topic', sub {
    my ($server, $data, $nick, $address) = @_;

    return unless chatnet_enabled($server);

    my ($target, $topic);
    if ($data =~ /^(\S+)\s+:(.*)$/s) {
        ($target, $topic) = ($1, $2);
    } elsif ($data =~ /^(\S+)\s+(.*)$/s) {
        ($target, $topic) = ($1, $2);
    } else {
        return;
    }

    return if substr($target, 0, 1) eq '#';

    $topic =~ s/^://;
    my $my_nick = $server->{nick} // '';
    my $target_key = (lc($target) eq lc($my_nick)) ? lc($nick) : lc($target);

    set_cached_dm_topic($server, $target_key, $topic);
    Irssi::statusbar_items_redraw('matterircd_dm_topic')
        if _is_active_window_target($server->{tag}, $target_key);
});

Irssi::signal_add('event 332', sub {
    my ($server, $data) = @_;

    return unless chatnet_enabled($server);

    my ($me, $target, $topic) = split(/\s+/, $data, 3);
    return unless $target && defined $topic;
    return if substr($target, 0, 1) eq '#';

    $topic =~ s/^://;
    my $my_nick = $server->{nick} // '';
    my $target_key = (lc($target) eq lc($my_nick)) ? lc($me) : lc($target);

    set_cached_dm_topic($server, $target_key, $topic);
    Irssi::statusbar_items_redraw('matterircd_dm_topic')
        if _is_active_window_target($server->{tag}, $target_key);
});

Irssi::signal_add('query created', sub { Irssi::statusbar_items_redraw('matterircd_dm_topic'); });


#==============================================================================

# Format WHOIS bot / special numerics (335 RPL_WHOISBOT / 320 RPL_WHOISSPECIAL)

our %active_whois;
our %active_whois_timers;
our $in_whois_print = 0;

sub clear_active_whois {
    return unless %active_whois || %active_whois_timers;
    my ($server) = @_;
    return unless $server;

    my $server_tag = lc($server->{tag} // '');
    delete $active_whois{$server_tag};
    if (my $timer = delete $active_whois_timers{$server_tag}) {
        Irssi::timeout_remove($timer);
    }
}

# Supported 320 RPL_WHOISSPECIAL key-value field mapping (key => canonical display label)
our %whois_supported_keys = (
    'avatar'    => 'photo',
    'directory' => 'directory',
    'email'     => 'email',
    'phone'     => 'phone',
    'photo'     => 'photo',
    'position'  => 'position',
    'role'      => 'role',
    'secure'    => 'secure',
);

sub sig_server_event_whois {
    my ($server, $raw_data, $sender_nick, $sender_address) = @_;

    return unless defined $raw_data;

    my $p = substr($raw_data, 0, 4);
    if ($p ne '320 ' && $p ne '335 ') {
        # Any subsequent IRC event (e.g. 318 End of WHOIS, 301 RPL_AWAY) immediately
        # purges unprinted captures so redirected/swallowed numerics never match later lines.
        clear_active_whois($server) if %active_whois || %active_whois_timers;
        return;
    }

    return unless chatnet_enabled($server);

    my $numeric = substr($raw_data, 0, 3);
    my $data    = substr($raw_data, 4);
    return unless length($data);

    # Strip raw trailing CR/LF
    $data =~ tr/\r\n//d;

    # IRC parameter structure: "[<client_nick>] <target_nick> :<text>"
    my $colon = index($data, ' :');
    return if $colon == -1;

    my $raw_payload = substr($data, $colon + 2);
    my $params      = substr($data, 0, $colon);

    my @p = split(' ', $params);
    return unless @p >= 1;

    my $target = (@p >= 2) ? $p[1] : $p[0];
    return if index($target, ':') != -1;

    my $server_tag   = lc($server->{tag} // '');
    my $display_text = $raw_payload;
    my $label;

    if ($numeric eq '335') {
        $label = ' bot      ';
    } else {
        # Inspect 320 RPL_WHOISSPECIAL payload prefix for key-value pairs (e.g. "position: ...", "photo: ...")
        my $kv_colon = index($raw_payload, ': ');
        if ($kv_colon > 0 && $kv_colon <= 12) {
            my $k = lc(substr($raw_payload, 0, $kv_colon));
            if (exists $whois_supported_keys{$k}) {
                my $display_key = $whois_supported_keys{$k};
                $label        = sprintf(' %-9.9s', $display_key);
                $display_text = substr($raw_payload, $kv_colon + 2);
            }
        }

        # If not a key-value prefix, check if it's the online/last-activity status line
        if (!defined $label) {
            if ($raw_payload =~ /\b(?:online|offline|away)\b/i || index($raw_payload, 'Last activity') != -1) {
                $label = ' online   ';
            } else {
                $label = ' special  ';
            }
        }
    }

    push @{$active_whois{$server_tag}}, {
        target   => lc($target),
        sender   => lc($sender_nick // ''),
        label    => $label,
        text     => $display_text,
        stripped => Irssi::strip_codes($raw_payload),
    };

    # Non-resetting 10 ms backstop timer (Irssi's API minimum) in case a script
    # redirects and suppresses the numeric with no subsequent server traffic.
    if (!exists $active_whois_timers{$server_tag}) {
        $active_whois_timers{$server_tag} = Irssi::timeout_add_once(10, sub {
            delete $active_whois{$server_tag};
            delete $active_whois_timers{$server_tag};
        }, undef);
    }
}
Irssi::signal_add_first('server event', \&sig_server_event_whois);

# Clear unmatched state at the end of raw incoming line dispatch (after irc_parse_incoming_line
# and server event dispatch complete) without registering 'event 320'/'event 335' handlers
# that would suppress Irssi's 'default event' fallback on unredirected /quote WHOIS replies.
Irssi::signal_add_last('server incoming', sub { clear_active_whois($_[0]) if %active_whois || %active_whois_timers; });

sub sig_print_text_whois_special {
    return unless %active_whois && !$in_whois_print;
    my ($text_dest, $text, $stripped) = @_;

    return unless $text_dest->{level} & Irssi::MSGLEVEL_CRAP();

    my $server = $text_dest->{server};
    return unless chatnet_enabled($server);
    my $server_tag = lc($server->{tag} // '');

    my $queue = $active_whois{$server_tag} or return;
    return unless @$queue;

    my $dest_target = lc($text_dest->{target} // '');

    # Correlate strictly through captured numeric dispatch context.
    # Note: fe-whois.c event_whois_default passes the server prefix ($sender_nick)
    # as $text_dest->{target}, whereas other handlers pass the target nick.
    my $item;
    for (my $i = 0; $i < @$queue; $i++) {
        if ($dest_target ne ''
            && $dest_target ne $queue->[$i]{target}
            && $dest_target ne $queue->[$i]{sender}) {
            next;
        }

        if (length($queue->[$i]{stripped}) && index($stripped, $queue->[$i]{stripped}) != -1) {
            $item = splice(@$queue, $i, 1);
            if (!@$queue) {
                clear_active_whois($server);
            }
            last;
        }
    }
    return unless $item;

    # Print directly through $text_dest->print to preserve the original destination's
    # window, server, server-tag attribution, and target-scoped logging metadata.
    # TextDest::print passes a literal "%s" format in C, so % escaping is not needed.
    $in_whois_print = 1;
    $text_dest->print("$item->{label}: $item->{text}");
    $in_whois_print = 0;

    Irssi::signal_stop();
}
Irssi::signal_add_first('print text', \&sig_print_text_whois_special);


#==============================================================================

# Remove an array's elements per their values
sub array_splice_values {
    my ($ar_ref, $uw_ref) = @_;
    my @array = @{$ar_ref};
    my @unwanted = @{$uw_ref};
    my %removals = map { $_ => 1 } @unwanted;
    my @keys = keys %removals;
    my @indices = grep { exists($removals{$array[$_]}) } 0..$#array;
    # Each time we remove index from @arr, the next correct index to delete will be reduced of $o
    my $o = 0;
    for (@indices) {
        splice(@array, $_-$o, 1);
        $o++;
    }
    return @array;
}

sub setup_colors {
    # Skip internal color setup when internal thread coloring is disabled
    return unless $CFG_THREAD_ID_COLORS;

    # Skip colors setup if we're using a fixed color
    return if $CFG_THREAD_ID_COLOR != -1;

    my $allowed_colors = uc Irssi::settings_get_str('matterircd_complete_thread_id_allowed_colors');
    my $unwanted_colors = uc Irssi::settings_get_str('matterircd_complete_thread_id_unwanted_colors');
    my $color_theme = lc Irssi::settings_get_str('matterircd_complete_thread_id_color_theme');

    # Only recompute if settings actually changed or on initial startup
    if ($COLOR_CONFIG_INITIALIZED
        && $allowed_colors eq $color_config{'allowed_colors'}
        && $unwanted_colors eq $color_config{'unwanted_colors'}
        && $color_theme eq $color_config{'color_theme'}) {
        return;
    }

    my @colors;

    if ($allowed_colors =~ /^[0-9A-Z]{2}( [0-9A-Z]{2})*$/) {
        @colors = split(' ', $allowed_colors);
        Irssi::print("[matterircd_complete] Setting allowed colors: @colors");
    } elsif ($allowed_colors =~ /^[0-9A-Z]{2}([0-9A-Z]{2})*$/ and length($allowed_colors) % 2 == 0) {
        @colors = ( $allowed_colors =~ m/../g );
        Irssi::print("[matterircd_complete] Setting allowed colors: @colors");
    } elsif (length($allowed_colors) != 0) {
        Irssi::print("[matterircd_complete] Ignoring matterircd_complete_thread_id_allowed_colors: invalid format ($allowed_colors)");
    } else {
        Irssi::print("[matterircd_complete] Setting allowed colors to all colors");
        @colors = @all_colors;
    }

    if (length($color_theme) != 0) {
        if ($color_theme eq "dark") {
            Irssi::print("[matterircd_complete] Removing colors incompatible with dark theme");
            @colors = array_splice_values(\@colors, \@dark_theme_unwanted);
        } elsif ($color_theme eq 'solarized-light') {
            Irssi::print("[matterircd_complete] Removing colors incompatible with solarized-light theme");
            @colors = array_splice_values(\@colors, \@solarized_light_theme_unwanted);
        } else {
            Irssi::print("[matterircd_complete] Ignoring unknown color theme $color_theme");
            Irssi::print("[matterircd_complete] Valid themes are dark, solarized-light");
        }
    }

    if ($unwanted_colors =~ /^[0-9A-Z]{2}( [0-9A-Z]{2})*$/) {
        my @unwanted = split(' ', $unwanted_colors);
        Irssi::print("[matterircd_complete] Removing unwanted colors");
        @colors = array_splice_values(\@colors, \@unwanted);
    } elsif ($unwanted_colors =~ /^[0-9A-Z]{2}([0-9A-Z]{2})*$/ and length($unwanted_colors) % 2 == 0) {
        my @unwanted = ($unwanted_colors =~ m/../g);
        Irssi::print("[matterircd_complete] Removing unwanted colors");
        @colors = array_splice_values(\@colors, \@unwanted);
    } elsif (length($unwanted_colors)) {
        Irssi::print("[matterircd_complete] Ignoring matterircd_complete_thread_id_unwanted_colors: invalid format ($unwanted_colors)");
    }

    if ($COLOR_CONFIG_INITIALIZED) {
        Irssi::print("[matterircd_complete] Config changed, existing threads might change colors!")
            if $allowed_colors ne $color_config{"allowed_colors"}
                    or $unwanted_colors ne $color_config{"unwanted_colors"}
                    or $color_theme ne $color_config{"color_theme"};
    } else {
        Irssi::print("[matterircd_complete] Thread colors have been set per your config");
    }
    $color_config{"allowed_colors"} = $allowed_colors;
    $color_config{"unwanted_colors"} = $unwanted_colors;
    $color_config{"color_theme"} = $color_theme;
    $COLOR_CONFIG_INITIALIZED = 1;
    Irssi::print("[matterircd_complete] You can check colors in use with /matterircd_complete_thread_id_get_colors");
    @thread_id_selected_colors = @colors;
}

sub cmd_matterircd_complete_thread_id_get_colors {
    my ($data, $server, $wi) = @_;

    if (!$CFG_THREAD_ID_COLORS) {
        _wi_print($wi, "Internal thread colors are disabled (matterircd_complete_thread_id_colors is OFF); using server-sent colors from matterircd when available");
        return;
    }

    # Display a warning if we're using a fixed color
    if ($CFG_THREAD_ID_COLOR != -1) {
        _wi_print($wi, "Thread_id_color is not set to -1");
        _wi_print($wi, "Threads will always take \x03${CFG_THREAD_ID_COLOR}this color\x0f");
        return;
    }

    my $colors_text = "Selected colors: ";
    foreach (@thread_id_selected_colors) {
        my $n = xcolor_to_irssi($_);
        $colors_text .= ($n =~ /^\cD/ ? "" : "\x03") . "$n$_";
    }
    $colors_text .= "\x0f";
    _wi_print($wi, $colors_text);
}
Irssi::command_bind('matterircd_complete_thread_id_get_colors', 'cmd_matterircd_complete_thread_id_get_colors');

Irssi::settings_add_bool('matterircd_complete', 'matterircd_complete_stats_output', 0);
sub stats_increment {
    my ($stats_ref) = @_;

    $$stats_ref += 1;
}

my $STARTUP_DATE = localtime();
sub stats_show {
    Irssi::print("[matterircd_complete] Started / loaded since ${STARTUP_DATE}");

    my $total = 0;
    my $entries;
    my $channels;

    my %cache = (
        'MSGTHREADID' => \%MSGTHREADID_CACHE,
        'MSGTHREAD_POST_ID' => \%MSGTHREADID_MOST_RECENT_CACHE,
        'NICKNAMES' => \%NICKNAMES_CACHE,
        'REPLIED' => \%REPLIED_CACHE,
        );

    my %stats = (
        'MSGTHREADID' => 0,
        'MSGTHREAD_POST_ID' => 0,
        'NICKNAMES' => 0,
        'REPLIED' => 0,
        );
    foreach my $key (sort keys %cache) {
        foreach my $channel (sort keys %{$cache{$key}}) {
            my $d = $cache{$key}->{$channel};
            if (scalar(@{$d}) == 0) {
                next;
            }
            $stats{$key} += scalar(@{$d});
        }
        $total += $stats{$key};
    }

    $entries = $stats{'MSGTHREADID'};
    $channels = keys %{$cache{'MSGTHREADID'}};
    Irssi::print("[matterircd_complete] ${entries} entries across ${channels} channels for msg/thread IDs cache (${MSGTHREADID_CACHE_STATS} updates)");

    $entries = $stats{'MSGTHREAD_POST_ID'};
    $channels = keys %{$cache{'MSGTHREAD_POST_ID'}};
    Irssi::print("[matterircd_complete] ${entries} entries across ${channels} channels for recent posts/replies to threads IDs cache (${MSGTHREADID_MOST_RECENT_CACHE_STATS} updates)");

    $entries = $stats{'NICKNAMES'};
    $channels = keys %{$cache{'NICKNAMES'}};
    Irssi::print("[matterircd_complete] ${entries} entries across ${channels} channels for nicknames cache (${NICKNAMES_CACHE_STATS} updates)");

    $entries = $stats{'REPLIED'};
    $channels = keys %{$cache{'REPLIED'}};
    Irssi::print("[matterircd_complete] ${entries} entries across ${channels} channels for threads replied to cache (${REPLIED_CACHE_STATS} updates)");

    my $dm_topics_count = 0;
    foreach my $tag (keys %DM_TOPIC_CACHE) {
        $dm_topics_count += scalar keys %{$DM_TOPIC_CACHE{$tag}};
    }
    $total += $dm_topics_count;
    Irssi::print("[matterircd_complete] ${dm_topics_count} DM topics cached");

    my $total_updates = $MSGTHREADID_CACHE_STATS + $MSGTHREADID_MOST_RECENT_CACHE_STATS + $NICKNAMES_CACHE_STATS + $REPLIED_CACHE_STATS;
    Irssi::print("[matterircd_complete] \x03%GSaved total of ${total} entries in the cache (${total_updates} total updates)…");
}
Irssi::command_bind('matterircd_complete_stats', 'stats_show');

my $CACHE_FILE = Irssi::get_irssi_dir() . '/matterircd_complete.cache';
my $exited;

sub save_cache_error {
    my ($err) = @_;

    Irssi::print("[matterircd_complete] \x03%RError saving matterircd_complete cache: $err")
        unless $exited;
    return;
}

sub save_cache {
    my ($output_stats) = @_;

    # Write to a temporary file in the same directory and rename() it over the
    # cache file (atomic within a filesystem), so being killed or crashing
    # part way through a save can't leave a truncated cache behind. Resolve
    # symlinks first so a symlinked cache file stays a symlink, and keep the
    # permissions of the existing file (e.g. if it was chmod 600).
    my $dest = Cwd::abs_path($CACHE_FILE) // $CACHE_FILE;
    my $tmp = "${dest}.tmp.$$";
    my $mode = (stat($dest))[2];
    $mode = defined($mode) ? ($mode & 0666) : 0666;

    # Remove any leftover and use O_EXCL so we never write through a symlink,
    # or into a file we didn't create, at the predictable temporary name.
    unlink($tmp);
    sysopen(my $fh, $tmp, O_WRONLY | O_CREAT | O_EXCL, $mode)
        or return save_cache_error($!);

    my %cache = (
        'MSGTHREADID' => \%MSGTHREADID_CACHE,
        'MSGTHREADID_MOST_RECENT_CACHE' => \%MSGTHREADID_MOST_RECENT_CACHE,
        'REPLIED' => \%REPLIED_CACHE,
        'REACTIONS' => \%REACTIONS_CACHE,
    );

    foreach my $key (sort keys %cache) {
        foreach my $channel (sort keys %{$cache{$key}}) {
            my $d = $cache{$key}->{$channel};
            if (not $d) {
                next;
            }
            if (scalar(@{$d}) == 0) {
                next;
            }
            my $entries;
            if ($key eq 'MSGTHREADID' || $key eq 'MSGTHREADID_MOST_RECENT_CACHE') {
                my $last_nick = $MSGTHREADID_LAST_NICK{$channel};
                $entries = join(',', map {
                    ($last_nick && defined $last_nick->{$_} && length $last_nick->{$_})
                        ? "$_:$last_nick->{$_}"
                        : $_
                } @{$d});
            } else {
                $entries = join(',', @{$d});
            }
            print($fh "${key} ${channel} ${entries}\n");
        }
    }

    # Save server-sent thread colors for IDs still in the caches
    foreach my $channel (sort keys %MSGTHREADID_SERVER_COLOR) {
        my $srv_colors = $MSGTHREADID_SERVER_COLOR{$channel};
        next unless $srv_colors;
        my %active;
        for my $list ($MSGTHREADID_CACHE{$channel}, $MSGTHREADID_MOST_RECENT_CACHE{$channel}, $REPLIED_CACHE{$channel}) {
            next unless $list;
            $active{$_} = 1 for @{$list};
        }
        my @pairs = map { "$_=$srv_colors->{$_}" }
            sort grep { exists $active{$_} && defined $srv_colors->{$_} && $srv_colors->{$_} =~ /^\d{2}\z/ }
            keys %{$srv_colors};
        if (@pairs) {
            print($fh "THREADCOLOR ${channel} " . join(',', @pairs) . "\n");
        }
    }

    # Save DM topics (newlines escaped to preserve single-line cache records)
    foreach my $tag (keys %DM_TOPIC_CACHE) {
        foreach my $target (keys %{$DM_TOPIC_CACHE{$tag}}) {
            my $topic = $DM_TOPIC_CACHE{$tag}{$target};
            if (length($topic)) {
                my $escaped_topic = $topic;
                $escaped_topic =~ s/\\/\\\\/g;
                $escaped_topic =~ s/\n/\\n/g;
                print($fh "DMTOPIC2 ${tag} ${target} ${escaped_topic}\n");
            }
        }
    }

    # close() fails if any earlier write did too, e.g. when the disk is full.
    # Keep the previous cache in that case rather than replacing it.
    if (not close($fh)) {
        my $err = $!;
        unlink($tmp);
        return save_cache_error($err);
    }
    if (not rename($tmp, $dest)) {
        my $err = $!;
        unlink($tmp);
        return save_cache_error($err);
    }

    $CACHE_DIRTY = 0;

    # eq "" so show stats on /matterircd_complete_cache_save command.
    if ($output_stats eq "true" || $output_stats eq "") {
        stats_show();
    }
}
Irssi::command_bind('matterircd_complete_cache_save', 'save_cache');

sub load_cache {
    open(my $fh, '<', $CACHE_FILE) or return;

    my %cache = (
        'MSGTHREADID' => \%MSGTHREADID_CACHE,
        'MSGTHREADID_MOST_RECENT_CACHE' => \%MSGTHREADID_MOST_RECENT_CACHE,
        'REPLIED' => \%REPLIED_CACHE,
        'REACTIONS' => \%REACTIONS_CACHE,
        );

    my $total = 0;
    while (<$fh>) {
        chomp;
        if (/^THREADCOLOR\s+(\S+)\s+(\S+)$/) {
            my ($channel, $entries) = ($1, $2);
            for my $pair (split(',', $entries)) {
                if ($pair =~ /^(.+)=(\d{2})$/) {
                    $MSGTHREADID_SERVER_COLOR{$channel}{$1} = $2;
                }
            }
            next;
        }
        if (/^DMTOPIC(2)?\s+(\S+)\s+(\S+)\s+(.*)$/) {
            my ($version, $tag, $target, $topic) = ($1, $2, $3, $4);
            if ($version) {
                $topic =~ s/\\([\\n])/$1 eq 'n' ? "\n" : '\\'/ge;
            }
            $DM_TOPIC_CACHE{$tag}{$target} = $topic;
            $total += 1;
            next;
        }
        my ($key, $channel, $entries) = split;
        next unless defined($entries) && exists $cache{$key};
        my @d = split(',', $entries);
        if ($key eq 'MSGTHREADID' || $key eq 'MSGTHREADID_MOST_RECENT_CACHE') {
            for my $item (@d) {
                if ($item =~ s/:(.+)$//) {
                    $MSGTHREADID_LAST_NICK{$channel}{$item} = $1;
                }
            }
        } elsif ($key eq 'REPLIED') {
            my %seen;
            @d = grep { !$seen{$_}++ } @d;
            $REPLIED_SET{$channel} = \%seen;
        }
        $cache{$key}->{$channel} = \@d;
        $total += scalar(@d);
    }
    close($fh);
    $CACHE_DIRTY = 0;

    Irssi::print("[matterircd_complete] \x03%GLoaded total of ${total} entries from disk cache…");
}

# Save the cache periodically, not only on unload/exit, so it survives
# irssi crashing or being killed. Interval is in minutes, 0 disables.
Irssi::settings_add_int('matterircd_complete', 'matterircd_complete_autosave_interval', 15);
# Irssi::timeout_add() croaks, which gets the script unloaded, if msecs
# does not fit in an int.
my $AUTOSAVE_MAX_MINUTES = int((2**31 - 1) / 60_000);
my $autosave_tag;
# -1 until the first setup_autosave(), as 0 means disabled (and announced),
# so an interval saved as 0 is still reported as disabled on startup.
my $autosave_msecs = -1;
sub autosave_cache {
    return if $exited || !$CACHE_DIRTY;

    my $output_stats = Irssi::settings_get_bool('matterircd_complete_stats_output') ? "true" : "false";
    save_cache($output_stats);
}

sub autosave_stop {
    Irssi::timeout_remove($autosave_tag) if defined $autosave_tag;
    $autosave_tag = undef;
    $autosave_msecs = 0;
}

sub setup_autosave {
    return if $exited;

    my $minutes = Irssi::settings_get_int('matterircd_complete_autosave_interval');
    $minutes = 0 if $minutes < 0;
    $minutes = $AUTOSAVE_MAX_MINUTES if $minutes > $AUTOSAVE_MAX_MINUTES;
    my $msecs = $minutes * 60_000;

    # Called on every settings change. Leave the running timer alone unless
    # the interval is what changed, so unrelated /set don't postpone saves.
    return if $msecs == $autosave_msecs;

    autosave_stop();
    if ($msecs == 0) {
        Irssi::print("[matterircd_complete] Autosave of cache to disk is disabled");
        return;
    }

    $autosave_tag = Irssi::timeout_add($msecs, \&autosave_cache, undef);
    $autosave_msecs = $msecs;
    my $every = ($minutes == 1) ? "minute" : "${minutes} minutes";
    Irssi::print("[matterircd_complete] Autosaving cache to disk every ${every}");
}

sub refresh_settings {
    $CFG_OVERRIDE_REPLY_PREFIX     = Irssi::settings_get_str('matterircd_complete_override_reply_prefix') // '';
    $CFG_THREAD_ID_COLORS          = Irssi::settings_get_bool('matterircd_complete_thread_id_colors');
    $CFG_THREAD_ID_COLOR           = Irssi::settings_get_int('matterircd_complete_thread_id_color');
    $CFG_THREAD_ID_ALLOW_BOLD      = Irssi::settings_get_bool('matterircd_complete_thread_id_allow_bold');
    $CFG_THREAD_ID_ALLOW_ITALIC    = Irssi::settings_get_bool('matterircd_complete_thread_id_allow_italic');
    $CFG_THREAD_ID_ALLOW_UNDERLINE = Irssi::settings_get_bool('matterircd_complete_thread_id_allow_underline');
    $CFG_SHORTEN_LEN               = Irssi::settings_get_int('matterircd_complete_shorten_message_thread_id');
    $CFG_THREAD_ID_MIN             = Irssi::settings_get_int('matterircd_complete_message_thread_id_min');
    $CFG_HIDE_PREFIX               = Irssi::settings_get_bool('matterircd_complete_shorten_message_thread_id_hide_prefix');
    $CFG_MSGTHREADID_CACHE_SIZE    = Irssi::settings_get_int('matterircd_complete_message_thread_id_cache_size');
    $CFG_NICK_CACHE_SIZE           = Irssi::settings_get_int('matterircd_complete_nick_cache_size');
    $CFG_REPLIED_CACHE_SIZE        = Irssi::settings_get_int('matterircd_complete_replied_cache_size');
    $CFG_ADD_NICK_REPLIED          = Irssi::settings_get_bool('matterircd_complete_add_nick_replied');
    $CFG_REPLY_AT_START            = Irssi::settings_get_bool('matterircd_complete_reply_msg_thread_id_at_start');
    $CFG_REACTIONS_CACHE_SIZE      = Irssi::settings_get_int('matterircd_complete_reactions_cache_size');
    $CFG_SEND_TYPING               = Irssi::settings_get_bool('matterircd_send_typing');
    $CFG_TYPING_WINDOW_ACTIVITY    = Irssi::settings_get_bool('matterircd_complete_typing_window_activity');
    $CFG_LIVE_PREVIEW_HIDE_NICK    = Irssi::settings_get_bool('matterircd_complete_live_thread_preview_hide_nick');
    $CFG_COLORS_ANSI_24BIT         = Irssi::settings_get_bool('colors_ansi_24bit');

    $CFG_FIXED_COLOR_IRC = ($CFG_THREAD_ID_COLOR != -1) ? sprintf("\x03%02d", $CFG_THREAD_ID_COLOR) : '';
    $CFG_FIXED_COLOR_FMT = ($CFG_THREAD_ID_COLOR != -1) ? (mirc_color_to_format($CFG_THREAD_ID_COLOR) || '%n') : '';

    rebuild_reply_prefix_regexes();
}

sub typing_cleanup_all {
    foreach my $server_tag (keys %typing_states) {
        foreach my $target (keys %{$typing_states{$server_tag}}) {
            _typing_window_activity_clear($server_tag, $target);
            foreach my $nick (keys %{$typing_states{$server_tag}{$target}}) {
                Irssi::timeout_remove($typing_states{$server_tag}{$target}{$nick});
            }
        }
    }
    %typing_states = ();
    %typing_threads = ();
    %typing_window_activity_promoted = ();
}

sub on_setup_changed {
    $CHATNETS_RAW            = undef;
    %CHATNET_BY_TAG          = ();
    $NICK_IGNORE_RAW         = undef;
    $CHANNEL_DONT_IGNORE_RAW = undef;
    $REACTIONS_DEFAULT_RAW   = undef;
    $last_preview_key        = undef;

    refresh_settings();
    setup_colors();
    rebuild_thread_color_tables();
    setup_autosave();
}
Irssi::signal_add('setup changed', 'on_setup_changed');
Irssi::signal_add('setup reread',  'on_setup_changed');

sub _reset_search_snapshots {
    $MSGTHREADID_CACHE_SEARCH_ENABLED = 0;
    $MSGTHREADID_CACHE_SEARCH_TARGET  = '';
    @MSGTHREADID_CACHE_COMBINED       = ();
    $MSGTHREADID_CACHE_INDEX          = 0;

    $NICKNAMES_CACHE_SEARCH_ENABLED   = 0;
    $NICKNAMES_CACHE_SEARCH_TARGET    = '';
    @NICKNAMES_CACHE_SEARCH           = ();
    $NICKNAMES_CACHE_INDEX            = 0;
}

sub on_window_changed {
    _reset_search_snapshots();
    $last_preview_key = undef;
    queue_thread_preview();
    Irssi::statusbar_items_redraw('matterircd_typing');
    Irssi::statusbar_items_redraw('matterircd_private');
    Irssi::statusbar_items_redraw('matterircd_dm_topic');
}
Irssi::signal_add('window changed', 'on_window_changed');

sub on_window_item_changed {
    _reset_search_snapshots();
    $last_preview_key = undef;
    queue_thread_preview();
    Irssi::statusbar_items_redraw('matterircd_typing');
    Irssi::statusbar_items_redraw('matterircd_private');
    Irssi::statusbar_items_redraw('matterircd_dm_topic');
}
Irssi::signal_add('window item changed', 'on_window_item_changed');

sub on_server_disconnected {
    my ($server) = @_;
    return unless $server;
    my $server_tag = $server->{tag};

    if (defined $server_tag) {
        if (exists $typing_states{$server_tag}) {
            # Remove all pending timeouts for this server
            foreach my $target (keys %{$typing_states{$server_tag}}) {
                # Clear level-1 activity for each target window before removing tracking state
                _typing_window_activity_clear($server_tag, $target);

                foreach my $nick (keys %{$typing_states{$server_tag}{$target}}) {
                    Irssi::timeout_remove($typing_states{$server_tag}{$target}{$nick});
                }
            }
            delete $typing_states{$server_tag};
            delete $typing_threads{$server_tag};
            Irssi::statusbar_items_redraw('matterircd_typing');
        }

        delete $last_typing_sent{$server_tag};
        delete $matterircd_priv_chans{$server_tag};
        delete $CHATNET_BY_TAG{$server_tag};
    }

    clear_active_whois($server);
}
Irssi::signal_add('server disconnected', 'on_server_disconnected');

sub UNLOAD {
    return if $exited;
    if (defined $preview_tag) {
        Irssi::timeout_remove($preview_tag);
        $preview_tag = undef;
    }
    typing_cleanup_all();
    exit_save();

    for my $timer (values %active_whois_timers) {
        Irssi::timeout_remove($timer);
    }
    %active_whois_timers = ();
    %active_whois        = ();
}

sub exit_save {
    $exited = 1;
    if (defined $preview_tag) {
        Irssi::timeout_remove($preview_tag);
        $preview_tag = undef;
    }
    autosave_stop();
    save_cache("true")
}
Irssi::signal_add('gui exit', 'exit_save');

# Set up on load!
refresh_settings();
setup_colors();
rebuild_thread_color_tables();
load_cache();
setup_autosave();
