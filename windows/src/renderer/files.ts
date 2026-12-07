import { tr } from '../shared/i18n'
import { Library, Project, addProject, edit as editCopy, infoFor, renewIdentifiers, sectionAssets, setInfo } from '../shared/model'
import { announce, edit, getState, warn } from './store'

export async function backUp(projectID?: string) {
  const { lib } = getState()
  const project = lib.projects.find(p => p.id === (projectID ?? lib.selectedProjectID))
  if (!project) return
  try {
    const path = await window.studio.backUpProject(project, lib.info, project.name)
    if (path) { announce(tr('Project saved')); void window.studio.revealInFolder(path) }
  } catch (e) { warn((e as Error).message) }
}

/** Adds a project file as a new project. */
export async function openProjectFile(path?: string) {
  try {
    const result = await window.studio.readProjectFile(path)
    if (!result) return
    const project: Project = result.project
    renewIdentifiers(project)
    edit(lib => {
      lib.projects.push(project)
      lib.selectedProjectID = project.id
      // What you've since written about a file wins over the backup.
      for (const [name, info] of Object.entries(result.info)) if (!lib.info?.[name]) setInfo(lib, name, info)
    })
    announce(tr('Opened “{0}”', project.name))
  } catch (e) { warn((e as Error).message) }
}
void addProject; void editCopy; void infoFor; void sectionAssets; void ({} as Library)
