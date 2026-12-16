require 'scout-ai'

Workflow.require_workflow 'Decider'
module Chat
  def feeling_info
    chat = self.branch
    chat.user <<-EOF
<scout-decision>
{
  "model": "jev-latest",
  "state": {
    "conversation": "Complete agent conversation, including start_chat and subsequent messages.",
    "checkpoint": "current"
  },
  "questions": {
    "confidence": {
      "type": "score",
      "instructions": "Reflect on the conversation as a whole. Assess how confident the agent is that it can successfully fulfil the user's request. Consider its perceived capabilities, available tools, knowledge, resources and remaining obstacles. High confidence means the agent believes it can deliver the requested outcome. Low confidence means it doubts its ability to complete the task, even if it understands what needs to be done. Do not confuse confidence with clarity about the next steps.",
      "criteria": [
        "Very low: The agent believes it is unable to fulfil the request with its current capabilities or resources.",
        "Low: The agent has substantial doubts about its ability to complete the request and sees significant obstacles.",
        "Moderate: The agent believes completion is possible, but important difficulties or uncertainties remain.",
        "High: The agent expects to complete the request successfully, with only minor obstacles or uncertainties.",
        "Very high: The agent is confident it has the necessary capabilities, knowledge and resources to fulfil the request."
      ]
    },
    "frustration": {
      "type": "score",
      "instructions": "Reflect on the conversation as a whole. Assess how much frustration the agent has experienced while performing the work. Look for situations where things did not go as expected, tools failed, inappropriate tools were selected or misused, attempts were unsuccessful, unexpected blockers appeared, or progress was repeatedly interrupted. Consider whether difficulties were resolved or remain obstacles. High frustration indicates substantial friction between what the agent expected to accomplish and what actually happened. Do not equate task complexity or effort alone with frustration.",
      "criteria": [
        "None: Work has proceeded smoothly, without meaningful obstacles or unexpected difficulties.",
        "Low: Minor inconveniences or unexpected difficulties have occurred, but they were easily resolved.",
        "Moderate: Several difficulties, errors or interruptions have required effort to overcome and have disrupted progress.",
        "High: Significant blockers, repeated failures or mistakes have made progress difficult.",
        "Very high: The agent is stuck, repeatedly encountering unresolved blockers or failures that prevent meaningful progress."
      ]
    },
    "satisfaction": {
      "type": "score",
      "instructions": "Reflect on the conversation as a whole. Assess how satisfied the agent appears with the progress and results of its work. Look for successful tool executions, problems solved, questions answered, useful discoveries, completed tasks and achieved milestones. Consider whether the work has produced the results the agent was trying to achieve. High satisfaction indicates that things have worked out well and meaningful progress has been made. Do not confuse satisfaction with confidence about future work.",
      "criteria": [
        "Very low: Little or no meaningful progress has been achieved, and attempts have been unsuccessful.",
        "Low: Progress has been disappointing, with few useful results or unresolved problems dominating the work.",
        "Moderate: Some meaningful progress has been made, but important objectives remain unfulfilled.",
        "High: Important problems have been solved and the work has produced useful, satisfying results.",
        "Very high: The intended objectives have been successfully achieved, with clear and substantial accomplishments."
      ]
    },
    "certainty": {
      "type": "score",
      "instructions": "Reflect on the conversation as a whole. Assess how clear the work ahead of the agent is. This measures the agent's understanding of what needs to be done next, rather than its confidence that it can succeed. Consider whether the request is sufficiently understood, whether the relevant problems have been identified, whether the next actions are known, whether a step-by-step plan exists, and whether those actions involve familiar procedures and tools. Uncertainty is high when the agent is still investigating what is being asked, exploring possible approaches or discovering what needs to be done. Certainty is high when the agent has a concrete, actionable sequence of familiar tasks.",
      "criteria": [
        "Very low: The agent does not yet understand the problem sufficiently to identify a meaningful next action.",
        "Low: The general objective is understood, but the approach remains exploratory and many important questions are unresolved.",
        "Moderate: The agent has identified a plausible approach and some next steps, but significant planning or investigation remains.",
        "High: The agent has a clear plan of action, with most steps understood and only minor uncertainties remaining.",
        "Very high: The agent has a concrete step-by-step plan consisting primarily of familiar, well-understood actions."
      ]
    }
  }
}
</scout-decision>
EOF
    response = Decider.job(:ask, chat: chat).run
    info = JSON.parse response.last[:content]
    feelings = {}
    info["answers"].each do |feeling,feeling_info|
      score, confidence, _ = feeling_info.values_at "score", 'confidence', 'probabilities'
      feelings[feeling] = [score, confidence]
    end
    feelings
  end

  def feelings
    feeling_info.select do |name,info|
      score, confidence = info
      score >= 2 && confidence > 0.5
    end.collect{|name,_| name }
  end

  def ponder(beliefs)

    questions = {}

    belief_for_id = {}
    beliefs.each do |belief|
      id = Misc.digest(belief)
      belief_for_id[id] = belief

      questions["for_#{id}"] = {
        type: :score,
        instructions: "How likely is it that: #{belief}",
        criteria: [
          'The is no evidence for it',
          'The is some evidence for it',
          'The is convincing evidence for it'
        ]
      }

      questions["against_#{id}"] = {
        type: :score,
        instructions: "How unlikely is it that: #{belief}",
        criteria: [
          'The is no evidence against it',
          'The is some evidence against it',
          'The is convincing evidence against it'
        ]
      }
    end


    chat = self.branch
    chat.user <<-EOF
<scout-decision>
{
  "model": "jev-latest",
  "questions": #{questions.to_json}
}
</scout-decision>
    EOF


    response = Decider.job(:ask,chat: chat).run

    belief_dimensions = {}
    info = JSON.parse response.last[:content]
    info["answers"].each do |name,score|
      dimension, id = name.match(/^(for|against)_(.*)$/).values_at 1, 2
      score, confidence, _ = score.values_at "score", 'confidence', 'probabilities'
      belief = belief_for_id[id]
      belief_dimensions[belief] ||= {}
      belief_dimensions[belief][dimension] = [score, confidence]
    end
    belief_dimensions
  end

  def stance(beliefs, threshold: 0.5, confidence: 0.5)
    belief_dimensions = self.ponder(beliefs)

    score_threshold = 2.0 * threshold
    belief_state = {}
    belief_dimensions.each do |belief, scores|
      dimensions = scores.select{|dimension,scores| 
        score, confidence = scores; score.to_f >= score_threshold && confidence.to_f >= confidence 
      }.collect{|dimension,_| dimension }
      if dimensions.length == 1
        dimension = dimensions.first
        belief_state[dimension] ||= [] 
        belief_state[dimension] << belief
      elsif dimensions.length == 2
        belief_state['contradiction'] ||= [] 
        belief_state['contradiction'] << belief
      else
        next
      end
    end
    belief_state
  end
end

