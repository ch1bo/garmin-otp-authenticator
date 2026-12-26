/* ciq-elfpatch: minimal ELF64 tweaks needed to run the Connect IQ simulator
 * against nix-provided libraries.
 *
 *   ciq-elfpatch hide FILE PREFIX...
 *     Rename all *defined* dynamic symbols starting with one of the prefixes
 *     (first character becomes 'Q'), so they stop interposing the symbols of
 *     shared libraries. The simulator statically embeds and exports old copies
 *     of FreeType, libpng and libjpeg; without this, e.g. the nix libfreetype
 *     calls into the simulator's FreeType internals and crashes.
 *
 *   ciq-elfpatch undefined FILE PREFIX...
 *     Print all *undefined* dynamic symbols starting with one of the prefixes,
 *     used to generate stubs for libraries not available in nixpkgs anymore.
 */
#include <elf.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

static int has_prefix(const char *name, int nprefixes, char **prefixes) {
  for (int i = 0; i < nprefixes; i++)
    if (strncmp(name, prefixes[i], strlen(prefixes[i])) == 0)
      return 1;
  return 0;
}

int main(int argc, char **argv) {
  if (argc < 4 || (strcmp(argv[1], "hide") && strcmp(argv[1], "undefined"))) {
    fprintf(stderr, "usage: %s hide|undefined FILE PREFIX...\n", argv[0]);
    return 2;
  }
  int hide = strcmp(argv[1], "hide") == 0;
  int fd = open(argv[2], hide ? O_RDWR : O_RDONLY);
  struct stat st;
  if (fd < 0 || fstat(fd, &st) < 0) {
    perror(argv[2]);
    return 1;
  }
  unsigned char *m = mmap(NULL, st.st_size, PROT_READ | (hide ? PROT_WRITE : 0),
                          MAP_SHARED, fd, 0);
  if (m == MAP_FAILED) {
    perror("mmap");
    return 1;
  }
  Elf64_Ehdr *eh = (Elf64_Ehdr *)m;
  if (memcmp(eh->e_ident, ELFMAG, SELFMAG) || eh->e_ident[EI_CLASS] != ELFCLASS64) {
    fprintf(stderr, "%s: not an ELF64 file\n", argv[2]);
    return 1;
  }

  Elf64_Shdr *sh = (Elf64_Shdr *)(m + eh->e_shoff);
  int renamed = 0;
  for (int i = 0; i < eh->e_shnum; i++) {
    if (sh[i].sh_type != SHT_DYNSYM)
      continue;
    Elf64_Sym *syms = (Elf64_Sym *)(m + sh[i].sh_offset);
    char *strtab = (char *)(m + sh[sh[i].sh_link].sh_offset);
    for (size_t j = 1; j < sh[i].sh_size / sizeof(Elf64_Sym); j++) {
      char *name = strtab + syms[j].st_name;
      if (!has_prefix(name, argc - 3, argv + 3))
        continue;
      if (!hide && syms[j].st_shndx == SHN_UNDEF) {
        puts(name);
      } else if (hide && syms[j].st_shndx != SHN_UNDEF) {
        name[0] = 'Q';
        renamed++;
      }
    }
  }
  if (hide)
    fprintf(stderr, "ciq-elfpatch: renamed %d symbols in %s\n", renamed, argv[2]);
  munmap(m, st.st_size);
  close(fd);
  return 0;
}
