#!/usr/bin/bash

# File: sandbox.engine.sh
# Copyright (c) 2024-2026 Adam Williams

# Executes the application in an unshare-mount-ulimit-umask-capsh sandbox
# The application as well as configuration is specified in a sandbox.myapp.cfg file

# This is a Bash solution
# The intention behind it is to show every step involved in sandboxing an application
# There are more steps than implemented here to be taken in order to securely sandbox an application
# Be aware that sandboxing can also be done using other wrappers such as systemd-run or bwrap

# ----------------------------------------------------------------------
# Usage:

# Use sandbox.bash.cfg as template for application specific script sandbox.myapp.cfg

# Add she-bang line calling this file (i.e. sandbox engine) with "$0" as only argument:
#   #!./sandbox.engine.sh "$0"

# Make sandbox.myapp.cfg file executable
#   chmod +x ./sandbox.myapp.cfg

# Call application specific script:
#   ./sandbox.myapp.cfg

# ----------------------------------------------------------------------
# Flow:

# sandbox.myapp.cfg -> (outer) sandbox.engine.sh (from she-bang line) which sources sandbox.myapp.cfg -> (inner) sandbox.engine.sh DUMMY_ARGUMENT which sources sandbox.myapp.cfg -> application
# The existence of DUMMY_ARGUMENT indicates that the sandbox engine must run as inner wrapper and not as outer wrapper

# ----------------------------------------------------------------------
# Notes:

# For chroot:       Add --chroot=/some/where  to capsh_options
# current_work_dir setting is ignored when chroot is used

# For user:         Add --user=myusername     to capsh_options

# For no-new-privs: Add --no-new-privs        to capsh_options
# This will prevent suid
# Not using it will severely weaken protection!

# ----------------------------------------------------------------------
# Not implemented:

#  Sandboxing /dev

#  Configurable enabling/disabling of daemonizing: setsid --fork nohup ... </dev/null &
#    daemonize=yes    -> daemonize_cmdline_header="setsid --fork nohup"

#  Configurable daemon logging 1>stdout.log 2>stderr.log &
#    daemonize_logfile=/var/local/log/daemon.log      -> daemonize_cmdline_footer="1>$daemonize_logfile.stdout 2>$daemonize_logfile.stderr </dev/null &"     ("1>/dev/null 2>/dev/null </dev/null &" if daemonize_logfile is empty)

#  setpriv option -reset-env

#  Remount /proc with hidepid or gid

# ----------------------------------------------------------------------
# For usage as daemon wrapper with or without logging:

# application="setsid --fork nohup ./sandbox.myapp.cfg 1>stdout.log 2>stderr.log </dev/null &"
# - OR -
# application="setsid --fork nohup ./sandbox.myapp.cfg 1>/dev/null 2>/dev/null </dev/null &"

# - AND -
# current_work_dir="/"
# umask=0

# For usage as plain wrapper:

# application="/usr/bin/bash --norc"

# ----------------------------------------------------------------------

# AS ROOT

if [ $(whoami) != "root" ]
  then echo "Please run as root"
  exit 1
fi

# ----------------------------------------------------------------------
# ----------------------------------------------------------------------
# Check arguments

# First shift command is used to compensate for argument shifting stemming from she-bang call
shift

if [ $# -lt 1 ];
then
  echo "ERROR: Arguments count (not enough)"
  exit 1

elif [ $# -gt 2 ];
then
  echo "ERROR: Arguments count (too many)"
  exit 1
fi

# ----------------------------------------------------------------------

TIMESTAMP=$(date -u '+%Y%m%d-%H%M%S')
echo "* Timestamp         : $TIMESTAMP"

echo "* Using script      : $0"

# ----------------------------------------------------------------------
# Read configuration file, i.e. sandbox.myapp.cfg

CONFIG_FILE="$1"

echo "* Using config file : $CONFIG_FILE"

if [ ! -f "$CONFIG_FILE" ]; then
  echo "ERROR: Config file does not exist"
  exit 1
fi

source "$CONFIG_FILE"

# ----------------------------------------------------------------------
# If being outer wrapper - call inner

if [ $# -eq 1 ];
then
  echo "* Running as outer wrapper"
  echo "* Outer PID         : $$"

  if [ -z ${unshare_options+x} ];   then echo "* ERROR: unshare_options is unset"; exit 1;   else echo "* unshare_options   : '$unshare_options'";    fi

  echo "* Calling inner wrapper"

  if [ -z ${sandbox_logfile} ];
  then
    unshare $unshare_options --kill-child "$0" DUMMY_ARGUMENT "$CONFIG_FILE" "inner"
  else
    unshare $unshare_options --kill-child "$0" DUMMY_ARGUMENT "$CONFIG_FILE" "inner" 1>$sandbox_logfile 2>&1 &
  fi

  RESULT=$?
  echo "* Returned from inner wrapper"
  echo "* Return code       : $RESULT"
  echo "* Outer PID         : $$"
  echo "* Outer wrapper done"
  echo "* --------------------"  
  exit $RESULT
fi

if [ $# -eq 2 ];
then
  if [ "$2" != "inner" ]
  then
    echo "ERROR: Expected 'inner' as second argument"
    exit 1
  fi
fi

# ----------------------------------------------------------------------
# Running as inner wrapper
# Checking configuration variables

echo "* Running as inner wrapper"
echo "* Inner PID         : $$"

# Variables must be set and not equal to the empty string
if [ -z "$application" ];          then echo "* ERROR: application is blank"; exit 1;       else echo "* application       : '$application'";        fi

# Variables must be set but may be equal to the equal string
if [ -z ${sandbox_logfile+x} ];    then echo "* ERROR: sandbox_logfile is unset"; exit 1;   else echo "* sandbox_logfile   : '$sandbox_logfile'";   fi
if [ -z ${current_work_dir+x} ];   then echo "* ERROR: current_work_dir is unset"; exit 1;  else echo "* current_work_dir  : '$current_work_dir'";   fi
if [ -z ${umask+x} ];              then echo "* ERROR: umask is unset"; exit 1;             else echo "* umask             : '$umask'";              fi
if [ -z ${ulimit_options+x} ];     then echo "* ERROR: ulimit_options is unset"; exit 1;    else echo "* ulimit_options    : '$ulimit_options'";     fi
if [ -z ${capsh_options+x} ];      then echo "* ERROR: capsh_options is unset"; exit 1;     else echo "* capsh_options     : '$capsh_options'";      fi

# ----------------------------------------------------------------------
# Setup sandbox

# Make /sys read-only
mount -o remount,ro,nosuid,nodev,noexec,noatime /sys

# Alway add --mount-proc to unshare_options when using --pid
# This way a new /proc is already in place here

# Make /proc read-only
mount  -o remount,ro,nosuid,nodev,noexec,noatime      /proc

# Another way could be to mount a new proc filesystem
#mount -t proc -o ro,nosuid,nodev,noexec,noatime proc /proc

# -----

echo
echo -n "* Iterating dirlist_readwrite_noexec  : "
for i in "${dirlist_readwrite_noexec[@]}"
do
  echo -n $i " "
  if [ ! -d "$i" ]; then echo ; echo "Directory (readwrite_noexec) does not exist: $i"; exit 1; fi
  mount --rbind --make-rprivate -o noatime,nodev,nosuid,noexec $i $i
done
echo

echo -n "* Iterating dirlist_readonly_noexec   : "
for i in "${dirlist_readonly_noexec[@]}"
do
  echo -n $i " "
  if [ ! -d "$i" ]; then echo ; echo "Directory (readonly_noexec) does not exist: $i"; exit 1; fi
  mount --rbind --make-rprivate -o noatime,nodev,nosuid,noexec,ro $i $i
done
echo

echo -n "* Iterating dirlist_readonly_exec     : "
for i in "${dirlist_readonly_exec[@]}"
do
  echo -n $i " "
  if [ ! -d "$i" ]; then echo ; echo "Directory (readonly_exec) does not exist: $i"; exit 1; fi
  mount --rbind --make-rprivate -o noatime,nodev,ro $i $i
done
echo

# -----

echo -n "* Iterating dirlist_blocked           : "
for i in "${dirlist_blocked[@]}"
do
  echo -n $i " "
  if [ ! -d "$i" ]; then echo ; echo "Directory (blocked) does not exist: $i"; exit 1; fi
  mount -t tmpfs -o "mode=000,size=1M" tmpfs $i
  mount --bind -o remount,noatime,nodev,nosuid,noexec,ro $i $i
done
echo

# -----

echo -n "* Iterating dirlist_temp              : "
for i in "${dirlist_temp[@]}"
do
  echo -n $i " "
  if [ ! -d "$i" ]; then echo ; echo "Directory (temp) does not exist: $i"; exit 1; fi
  mount -t tmpfs -o "mode=1777,size=256M" tmpfs $i
  mount --bind -o noatime,nodev,nosuid,noexec,rw $i $i
done
echo

# -----

echo
echo -n "* Setting resource limits             : "

IFS=';' read -ra ulimit_options_array <<< "$ulimit_options"
for i in "${ulimit_options_array[@]}"
do
  i=$(echo "$i" | tr -d [:space:])
  echo -n "$i ; "
  ulimit -$i
done
echo

# -----

if [ "$current_work_dir" != "" ]
then
  echo "* Changing current work dir           : $current_work_dir"
  cd "$current_work_dir"
else
  echo "* Not changing current work dir"
fi

# -----

if [ "$umask" != "" ]
then
  echo "* Changing umask                      : $umask"
  umask "$umask"
else
  echo "* Not changing umask"
fi

# ----------------------------------------------------------------------
# Done setting up - calling application

echo
echo "* Dropping capabilities"  
echo "* Entering sandbox"
echo

/sbin/capsh   $capsh_options -- -c "                    $application"
#/sbin/capsh  $capsh_options -- -c "setpriv             $application"
#/sbin/capsh  $capsh_options -- -c "setpriv --reset-env $application"

# ----------------------------------------------------------------------
# Wrapping up

echo
echo "* Exiting sandbox"
echo "* Inner PID: $$"
echo "* Exiting inner wrapper"

# ----------------------------------------------------------------------
# ----------------------------------------------------------------------

