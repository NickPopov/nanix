#include <stdio.h>
#include <stdlib.h>
#include <dirent.h>
#include <ctype.h>
#include <string.h>
#include <unistd.h>
#include <sys/wait.h>

int is_number(const char *str)
{
    for (int i = 0; str[i] != '\0'; i++)
    {
        if (!isdigit((unsigned char)str[i]))
        {
            return 0;
        }
    }
    return 1;
}

int ps()
{
    const char *path = "/proc";
    DIR *dir = opendir(path);
    if (!dir)
    {
        perror("opendir");
        return 1;
    }

    printf("pid\tppid\tpgid\tsid\n");

    struct dirent *item;
    while ((item = readdir(dir)) != NULL)
    {
        if ((item->d_type == DT_DIR) && is_number(item->d_name))
        {
            char statusPath[512];
            const char *format = "%s/%s/status";
            snprintf(statusPath, sizeof(statusPath), format, path, item->d_name);
            FILE *status = fopen(statusPath, "r");
            if (!status)
            {
                continue;
            }

            int ppid = 0;
            char s[256];
            while (fgets(s, sizeof(s), status) != NULL)
            {
                if (strncmp(s, "PPid:", strlen("PPid:")) == 0)
                {
                    ppid = atoi(s + 5);
                    break;
                }
            }
            fclose(status);

            int pid = atoi(item->d_name);
            pid_t pgid = getpgid(pid);
            pid_t sid = getsid(pid);

            printf("%d\t%d\t%d\t%d\n", pid, ppid, pgid, sid);
        }
    }

    closedir(dir);

    return 0;
}

int myFork()
{
    pid_t pid = getpid();
    printf("PID %d\n", pid);
    fflush(stdout);
    pid_t childPid = fork();
    if (childPid < 0)
    {
        perror("fork");
        return 1;
    }

    if (childPid == 0)
    {
        printf("child: PID %d, PPID %d\n", getpid(), getppid());
        printf("child: sleeping...\n");
        sleep(20);
        exit(42);
    }
    else
    {
        printf("parent: PID %d, PPID %d\n", getpid(), getppid());
        printf("parent: waiting...\n");
        int status;
        waitpid(childPid, &status, 0);
        if (WIFEXITED(status))
        {
            int code = WEXITSTATUS(status);
            printf("Child exited normally with code %d\n", code);
        }
    }

    return 0;
}

int cow()
{
    int x = 1;
    printf("x = %d, &x = %p\n", x, (void *)&x);
    printf("fork\n");
    fflush(stdout);
    pid_t childPid = fork();
    if (childPid < 0)
    {
        perror("fork");
        return 1;
    }

    if (childPid == 0)
    {
        x = 100;
        printf("child: x = %d, &x = %p\n", x, (void *)&x);
        exit(42);
    }
    else
    {
        int status;
        if (waitpid(childPid, &status, 0) != -1)
        {
            if (WIFEXITED(status))
            {
                int code = WEXITSTATUS(status);
                printf("Child exited normally with code %d\n", code);
            }
        }
        else
        {
            perror("waitpid");
        }
        printf("parent: x = %d, &x = %p\n", x, (void *)&x);
    }

    return 0;
}

int zombie()
{
    printf("fork\n");
    fflush(stdout);

    pid_t childPid = fork();
    if (childPid < 0)
    {
        perror("fork");
        return 1;
    }

    if (childPid == 0)
    {
        printf("child: PID %d\n", getpid());
        printf("child: exit\n");
        exit(42);
    }
    else
    {
        printf("parent: PID %d\n", getpid());
        printf("parent: sleeping...\n");
        sleep(20);

        int status;
        if (waitpid(childPid, &status, 0) != -1)
        {
            if (WIFEXITED(status))
            {
                int code = WEXITSTATUS(status);
                printf("Child exited normally with code %d\n", code);
            }
        }
        else
        {
            perror("waitpid");
        }
    }

    return 0;
}

int orphan()
{
    printf("fork\n");
    fflush(stdout);

    pid_t childPid = fork();
    if (childPid < 0)
    {
        perror("fork");
        return 1;
    }

    if (childPid == 0)
    {
        for (int i = 0; i < 5; i++)
        {
            printf("child: PID %d, PPID %d\n", getpid(), getppid());
            sleep(1);
        }
        printf("child: done\n");
    }
    else
    {
        printf("parent: PID %d\n", getpid());
        printf("parent: exit\n");
        exit(0);
    }   

    return 0;
}

int main(int argc, char *argv[])
{
    if (argc < 2)
    {
        printf("usage: %s ps|fork|cow|zombie|orphan\n", argv[0]);
        return 1;
    }

    if (strcmp(argv[1], "ps") == 0)
    {
        return ps();
    }
    else if (strcmp(argv[1], "fork") == 0)
    {
        return myFork();
    }
    else if (strcmp(argv[1], "cow") == 0)
    {
        return cow();
    }
    else if (strcmp(argv[1], "zombie") == 0)
    {
        return zombie();
    }
    else if (strcmp(argv[1], "orphan") == 0)
    {
        return orphan();
    }
    else
    {
        printf("Input %s not found!\n", argv[1]);
    }

    return 1;
}