# sandbox
Sandbox application or daemon on (Debian) Linux using Bash shell script

## Features
  - Unshare namespaces
  - Remount directories read-only and/or no-execute
  - Set umask
  - Set user limits (ulimits) 
  - Set capabilities
  - Set no-new-privs bit
  - Enable optional sandbox logfile

## Please note
  - This is a Bash solution
  - The intention behind it is to show steps involved in sandboxing an application
  - There are more steps than implemented here to be taken in order to securely sandbox an application
  - Be aware that sandboxing can also be done using other wrappers such as systemd-run or bwrap
