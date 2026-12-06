# shellcheck shell=bash
#
# archive.sh - the archive of the resources (sources/*.tgz): which one it is, what it holds, where each of its files goes, and a copy
# of it unpacked to read from. Sourced by run.sh (it only defines functions). Needs log.sh. Variables it sets:
#   ARCHIVE   the path of the archive, empty when there is none
#   LISTING   the names of its members, one per line (resources/42.obj); empty until archive_list has read and checked them
#   REL       the place of one member in this folder (42.obj), set by archive_path and archive_dir
#   WORK      the temporary folder the archive is unpacked in, empty when there is none

# archive_tar ARGS...   tar, without the warnings of GNU tar about the extended attributes macOS writes in an archive
# ("Ignoring unknown extended header keyword 'LIBARCHIVE.xattr...'"): the archive is kept as the intranet gives it. Any other
# message is shown, and the status is tar's.
archive_tar()
{
	local status

	{ tar "$@" 2>&1 1>&3 3>&- | grep -v 'unknown extended header keyword' >&2; status=${PIPESTATUS[0]}; } 3>&1
	return "$status"
}

# archive_find   sets ARCHIVE from sources/. One archive is expected, and two are an error.
archive_find()
{
	local found

	ARCHIVE=
	for found in sources/*.tgz; do
		[ -f "$found" ] || continue
		[ -z "$ARCHIVE" ] || log_fail "more than one archive in sources/ ($ARCHIVE and $found): keep one"
		ARCHIVE=$found
	done
}

# archive_list   reads the names of the archive into LISTING. A name that would leave this folder, or reach sources/ (the modules) or
# .git, stops everything before anything is extracted or removed: LISTING only has names that were checked.
archive_list()
{
	local names member

	names=$(archive_tar -tzf "$ARCHIVE") || log_fail "cannot read $ARCHIVE"
	LISTING=
	while IFS= read -r member; do
		archive_path "$member" || :
	done <<< "$names"
	LISTING=$names
}

# archive_path MEMBER   sets REL to the place of a file of the archive in this folder: resources/42.obj goes to 42.obj (the top
# folder of the archive is left out). Returns 1 for what is not a file to extract: a folder, the top folder, a file outside of it,
# and a run.sh (this one stays). A name that is not allowed stops everything.
archive_path()
{
	REL=${1#./}
	case $REL in */*) REL=${REL#*/} ;; *) return 1 ;; esac
	case /$REL/ in
		*/../* | /sources/* | /.git/*) log_fail "$ARCHIVE holds a file that cannot be extracted here ($1): it leaves the folder, or is in sources/ or .git" ;;
	esac
	case $REL in '' | */) return 1 ;; esac
	[ "$REL" != run.sh ] || return 1
}

# archive_dir MEMBER   sets REL to the place of a folder of the archive in this folder: resources/textures/ goes to textures.
# Returns 1 for the rest.
archive_dir()
{
	archive_path "$1" && return 1
	case ${1#./} in */) ;; *) return 1 ;; esac
	REL=${1#./}
	REL=${REL#*/}
	REL=${REL%/}
	[ -n "$REL" ]
}

# archive_unpack   unpacks the archive in a temporary folder, WORK, and makes it readable whatever the modes it holds. When it cannot,
# it says why, leaves nothing behind and returns 1.
archive_unpack()
{
	WORK=$(mktemp -d "${TMPDIR:-/tmp}/scop_resources.XXXXXX") || { WORK=; log_warn "cannot make a temporary folder"; return 1; }
	if ! archive_tar -xzf "$ARCHIVE" -C "$WORK"; then
		log_warn "cannot extract $ARCHIVE"
		archive_forget
		return 1
	fi
	chmod -R u+rwX "$WORK"
}

# archive_forget   removes WORK (run.sh does it when it ends, whatever way it ends).
archive_forget()
{
	[ -z "${WORK:-}" ] || rm -rf "$WORK"
	WORK=
}
