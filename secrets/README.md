# Runtime secrets

Create `panel_password.txt` before the first deployment:

```bash
umask 077
printf '%s' 'Replace_With_A_Strong_Password' > secrets/panel_password.txt
```

The file is ignored by Git. The initial password must contain 8-30 characters
from the character set supported by the official 1Panel installer:
letters, numbers, and `_!@#$%*,.?`.

After the first successful start, 1Panel stores its user data in the persistent
database. The secret file is still mounted for predictable container recreation,
but changing it does not reset an existing panel password.
