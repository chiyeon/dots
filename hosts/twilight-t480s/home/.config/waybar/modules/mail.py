#!/usr/bin/python

import os
import sys
import imaplib

# mail.py is a symlink into the dots repo, and Python looks for imports next
# to the real file, i.e. inside the repo. Look in ~/.config/waybar first so
# mailsecrets.py can live outside the repo, and don't write a .pyc of it.
sys.path.insert(0, os.path.join(
    os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "waybar"))
sys.dont_write_bytecode = True

import mailsecrets

def getmails(username, password, server):
    imap = imaplib.IMAP4_SSL(server, 993)
    imap.login(username, password)
    imap.select('INBOX')
    ustatus, uresponse = imap.uid('search', None, 'UNSEEN')
    if ustatus == 'OK':
        unread_msg_nums = uresponse[0].split()
    else:
        unread_msg_nums = []

    fstatus, fresponse = imap.uid('search', None, 'FLAGGED')
    if fstatus == 'OK':
        flagged_msg_nums = fresponse[0].split()
    else:
        flagged_msg_nums = []

    return [len(unread_msg_nums), len(flagged_msg_nums)]

ping = os.system("ping " + mailsecrets.server + " -c1 > /dev/null 2>&1")
if ping == 0:
    mails = getmails(mailsecrets.username, mailsecrets.password, mailsecrets.server)
    text = ''
    alt = ''

    if mails[0] > 0:
        text = alt = str(mails[0])
        if mails[1] > 0:
            alt = str(mails[1]) + "  " + alt
    else:
        exit(1)

    print('{"text":"' + text + '", "alt": "' + alt + '"}')

else:
    exit(1)
