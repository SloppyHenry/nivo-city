# Patch notes

Two files per release, named after the tag:

- `v0.4.0.en.md` – English. Becomes the GitHub release text.
- `v0.4.0.de.md` – German. Shown on the German website.

Push them before the tag. When the tag is pushed, the release workflow uses the
English file as release text, and the website picks up both (patch notes page,
news teaser, download buttons). Without a German file the German site shows the
English text with a note.

The first paragraph is the teaser on the website's start page.

Template:

```markdown
One or two sentences: the highlight of this version.

## New
- ...

## Improved
- ...

## Fixed
- ...
```

Without an English file, the release gets GitHub's generated list of merged pull
requests. Mark a release as *pre-release* to tease it on the website before it
becomes the main download.
