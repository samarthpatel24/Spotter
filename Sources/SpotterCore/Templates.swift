// Generated from Tests/SpotterCoreTests/Fixtures (a test keeps them equal). Starts for New spotter.
public enum Templates {
    public struct Template: Sendable { public let id, name, about, text: String }
    public static let all: [Template] = [
        Template(id: "agents", name: "Agents", about: "Coding agent sessions: who needs you, who is working", text: ##"""
{
  "name": "Agents",
  "icon": "agent",
  "sources": {
    "agents": {
      "url": "file://~/.config/spotter/agents",
      "every": "1s"
    }
  },
  "subtitle": "= d.filter(s => s.status === 'working').length + ' working · ' + d.length + (d.length === 1 ? ' session' : ' sessions')",
  "status": {
    "word": "= d.some(s => s.status === 'needs_you') ? 'needs_you' : d.some(s => s.status === 'working') ? 'working' : 'idle'"
  },
  "bar": {
    "badge": "= d.filter(s => s.status === 'needs_you').length"
  },
  "blocks": [
    {
      "id": "sessions",
      "type": "sessions",
      "title": "Sessions"
    }
  ],
  "alerts": [
    {
      "when": "= d.filter(s => s.status === 'needs_you').map(s => s.project).join(', ')",
      "changes": true,
      "say": "Needs you: {value}",
      "show": "banner"
    },
    {
      "when": "= d.filter(s => s.status === 'done' && Date.now() / 1000 - s.ended < 30).map(s => s.project).join(', ')",
      "changes": true,
      "say": "Finished: {value}"
    }
  ]
}
"""##),
        Template(id: "jobs", name: "Jobs", about: "Background jobs started with spotter run", text: ##"""
{
  "name": "Jobs",
  "icon": "bolt",
  "sources": {
    "jobs": {
      "url": "file://~/.config/spotter/jobs",
      "every": "2s"
    }
  },
  "subtitle": "= d.filter(j => (['running', 'starting'].includes(j.status) && !(Date.now() / 1000 - j.seen <= 15) ? 'lost' : j.status) === 'running').length + ' running'",
  "status": {
    "word": "= d.some(j => ['failed', 'lost'].includes((['running', 'starting'].includes(j.status) && !(Date.now() / 1000 - j.seen <= 15) ? 'lost' : j.status))) ? 'failed' : d.some(j => (['running', 'starting'].includes(j.status) && !(Date.now() / 1000 - j.seen <= 15) ? 'lost' : j.status) === 'running') ? 'running' : 'idle'"
  },
  "bar": {
    "badge": "= d.filter(j => (['running', 'starting'].includes(j.status) && !(Date.now() / 1000 - j.seen <= 15) ? 'lost' : j.status) === 'running').length"
  },
  "blocks": [
    {
      "id": "jobs",
      "type": "table",
      "title": "Background jobs",
      "rows": "= d.slice().reverse()",
      "columns": [
        {
          "label": "Job",
          "value": "name",
          "sub": "tail[-1]"
        },
        {
          "label": "Done",
          "value": "= r.progress ? Math.round(100 * r.progress.done / r.progress.total) + '%' : ''",
          "sub": "= r.progress && r.progress.eta && r.status === 'running' ? (m => m >= 60 ? Math.floor(m / 60) + ' h ' + m % 60 + ' min left' : m + ' min left')(Math.max(1, Math.round((r.progress.eta - Date.now() / 1000) / 60))) : r.progress && r.progress.total !== 100 ? r.progress.done + ' of ' + r.progress.total : ''",
          "align": "right"
        },
        {
          "label": "Status",
          "value": "= ['running', 'starting'].includes(r.status) && !(Date.now() / 1000 - r.seen <= 15) ? 'lost' : r.status",
          "fmt": "badge"
        }
      ]
    }
  ],
  "alerts": [
    {
      "when": "= d.filter(j => ['failed', 'lost'].includes((['running', 'starting'].includes(j.status) && !(Date.now() / 1000 - j.seen <= 15) ? 'lost' : j.status))).map(j => j.name).join(', ')",
      "changes": true,
      "say": "Stopped working: {value}",
      "show": "banner"
    }
  ]
}
"""##),
        Template(id: "ports", name: "Ports", about: "Dev servers and anything else listening on this Mac, and who started each", text: ##"""
{
  "name": "Ports",
  "icon": "globe",
  "sources": {
    "ports": {
      "url": "app://ports",
      "every": "5s"
    }
  },
  "subtitle": "= (n => n + (n === 1 ? ' port' : ' ports') + ' open')(d.filter(p => p.port < 49152).length)",
  "status": {
    "word": "= d.some(p => p.port < 49152) ? 'running' : 'idle'"
  },
  "bar": {
    "badge": "= d.filter(p => p.port < 49152).length"
  },
  "blocks": [
    {
      "id": "ports",
      "type": "table",
      "title": "Listening on this Mac",
      "rows": "= d.filter(p => p.port < 49152)",
      "columns": [
        {
          "label": "Port",
          "value": "port",
          "fig": true
        },
        {
          "label": "What",
          "value": "project",
          "sub": "command"
        },
        {
          "label": "From",
          "value": "from"
        }
      ],
      "actions": [
        {
          "label": "Open",
          "open": "url"
        },
        {
          "label": "Stop",
          "stop": "pid"
        }
      ]
    }
  ]
}
"""##),
        Template(id: "tasks", name: "Tasks", about: "Long work your agent reports with spotter task", text: ##"""
{
  "name": "Tasks",
  "icon": "progress",
  "sources": {
    "tasks": {
      "url": "file://~/.config/spotter/tasks",
      "every": "2s"
    }
  },
  "subtitle": "= d.filter(t => t.status === 'running').length + ' running'",
  "status": {
    "word": "= d.some(t => t.status === 'failed') ? 'failed' : d.some(t => t.status === 'running' && Date.now() / 1000 - t.updated > 1800) ? 'stalled' : d.some(t => t.status === 'running') ? 'running' : 'idle'"
  },
  "bar": {
    "badge": "= d.filter(t => t.status === 'running').length"
  },
  "blocks": [
    {
      "id": "tasks",
      "type": "table",
      "title": "Tasks",
      "rows": "= d.slice().sort((a, b) => b.updated - a.updated)",
      "columns": [
        {
          "label": "Task",
          "value": "name",
          "sub": "= [r.project, r.note].filter(x => x).join(' · ')"
        },
        {
          "label": "Done",
          "value": "= r.total ? Math.round(100 * r.done / r.total) + '%' : r.done",
          "align": "right"
        },
        {
          "label": "Status",
          "value": "= r.status === 'running' && Date.now() / 1000 - r.updated > 1800 ? 'stalled' : r.status",
          "fmt": "badge"
        }
      ]
    }
  ],
  "alerts": [
    {
      "when": "= d.filter(t => t.status === 'failed' || (t.status === 'running' && Date.now() / 1000 - t.updated > 1800)).map(t => t.name).join(', ')",
      "changes": true,
      "say": "Needs a look: {value}",
      "show": "banner"
    }
  ]
}
"""##),
        Template(id: "status", name: "GitHub status", about: "GitHub's status page: anything not operational", text: ##"""
{
  "name": "GitHub status",
  "icon": "globe",
  "link": "https://www.githubstatus.com",
  "sources": {
    "gh": {
      "url": "https://www.githubstatus.com/api/v2/summary.json",
      "every": "1m"
    }
  },
  "status": {
    "word": "status.description",
    "tone": "status.indicator"
  },
  "bar": {
    "blocks": [
      "issues"
    ]
  },
  "blocks": [
    {
      "id": "issues",
      "type": "value",
      "title": "Components with issues",
      "value": "= d.components.filter(c => c.status != 'operational').length"
    },
    {
      "id": "components",
      "type": "table",
      "title": "Components",
      "rows": "= d.components.filter(c => !c.name.startsWith('Visit'))",
      "columns": [
        {
          "label": "Component",
          "value": "name"
        },
        {
          "label": "Status",
          "value": "status",
          "fmt": "badge",
          "align": "right"
        }
      ]
    }
  ]
}
"""##),
        Template(id: "focus", name: "Focus timer", about: "25 minutes of focus, 5 of break", text: ##"""
{
  "name": "Focus",
  "icon": "timer",
  "bar": {
    "blocks": [
      "timer"
    ]
  },
  "blocks": [
    {
      "id": "timer",
      "type": "timer",
      "title": "Focus",
      "focus": "25m",
      "break": "5m",
      "goal": 6
    }
  ],
  "hotkey": "option+shift+f"
}
"""##),
        Template(id: "pages", name: "Links", about: "A web page and links you open often", text: ##"""
{
  "name": "Pages",
  "icon": "link",
  "look": {
    "theme": "paper"
  },
  "bar": {
    "blocks": [],
    "icon": "none"
  },
  "blocks": [
    {
      "id": "page",
      "type": "page",
      "title": "Page",
      "url": "https://en.wikipedia.org/wiki/Menu_bar",
      "height": 300
    },
    {
      "id": "links",
      "type": "links",
      "title": "Links",
      "items": [
        {
          "label": "Resume (put your link here)",
          "url": "https://example.com"
        },
        {
          "label": "GitHub",
          "url": "https://github.com"
        }
      ]
    }
  ]
}
"""##),
    ]
}
