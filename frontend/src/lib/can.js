/** Le compte connecté a-t-il cette tâche ? Toujours vrai pour un compte principal ;
    pour un membre d'équipe, seulement si la tâche lui a été attribuée (js/team.js). */
export const can = (task) => !window.SU || !window.SU.can || window.SU.can(task);
/** Au moins une des tâches. */
export const canAny = (...tasks) => tasks.some(can);
