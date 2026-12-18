import 'package:flutter/material.dart';

import '../domain/models.dart';

/// Explains an Alembra version that is on the Product Roadmap but not yet
/// implemented. Closing it changes nothing: the app stays on its current version.
Future<void> showRoadmapDialog(BuildContext context, ProductConfig product) => showDialog<void>(
  context: context,
  builder: (_) => RoadmapDialog(info: roadmapInfo[product]!),
);

/// Roadmap copy for each unimplemented version (docs/AlembraTeam_ProductVision.md,
/// SDLC/1-ProductManagement/ProductRoadmap.md).
const roadmapInfo = <ProductConfig, RoadmapInfo>{
  ProductConfig.alembraTeam: RoadmapInfo(
    product: ProductConfig.alembraTeam,
    tagline: 'Alembra for every member of your organization',
    summary:
        'AlembraTeam is a lightweight version of this app for members of a consultancy or company. '
        'It runs on any standard laptop or in a web browser, needs no GPU, and connects to your '
        'organization\'s AlembraEnterprise server instead of a personal AlembraPro backend. '
        'Everyone keeps consulting their favorite models, and the Winners they pick teach one '
        'shared Team LLM that the whole organization uses.',
    epics: 'EP-012',
    features: [
      RoadmapPoint(
        Icons.laptop_chromebook,
        'No GPU, no install',
        'Run as a desktop app or as a browser PWA served by AlembraEnterprise. Local GPU and Ollama '
            'features are hidden, so any standard laptop works.',
      ),
      RoadmapPoint(
        Icons.groups_outlined,
        'Team LLM in your Model Inventory',
        'Each Team LLM your organization publishes appears in your Model Inventory automatically, '
            'ready to consult next to frontier models.',
      ),
      RoadmapPoint(
        Icons.sync,
        'Your Winners teach the Team LLM',
        'Approved Roster Consultation Preference Pairs sync upstream to AlembraEnterprise and '
            'train the shared Team LLM overnight.',
      ),
      RoadmapPoint(
        Icons.verified_user_outlined,
        'Data Steward review',
        'Before training, Data Stewards approve Preference Pairs (or votes are weighted by role), '
            'so one person\'s picks cannot override the organization\'s standards.',
      ),
      RoadmapPoint(
        Icons.lock_person_outlined,
        'Client confidentiality',
        'Client-specific facts stay in RAG, scoped by role to each project or client. Only '
            'de-identified reasoning, methods and style train the Team LLM weights.',
      ),
    ],
    benefits: [
      RoadmapPoint(
        Icons.savings_outlined,
        'Removes the hardware bottleneck',
        'A 30-person consultancy does not need 30 GPU workstations: one central server trains and '
            'serves the Team LLM for everyone.',
      ),
      RoadmapPoint(
        Icons.psychology_outlined,
        'Keeps institutional judgment',
        'When a senior partner or principal engineer leaves, their standards stay behind in the '
            'Team LLM instead of leaving with them.',
      ),
      RoadmapPoint(
        Icons.hub_outlined,
        'Unifies frontier usage',
        'People keep their preferred frontier models (for example one for code, another for '
            'strategy), while the winning answers all train one shared model.',
      ),
    ],
    requires: 'An AlembraEnterprise server for your organization.',
  ),
  ProductConfig.alembraEnterprise: RoadmapInfo(
    product: ProductConfig.alembraEnterprise,
    tagline: 'Your organization\'s self-hosted Alembra platform',
    summary:
        'AlembraEnterprise is the central backend for an organization. You host it on-premises or '
        'in a private VPC. It collects the Preference Pairs approved by AlembraTeam users, removes '
        'personal and client data, trains Team LLMs on central GPU servers, and serves them to '
        'everyone at once. Pointing a client at it is a Gateway URL change, not a different app.',
    epics: 'EP-013, EP-014, EP-015',
    features: [
      RoadmapPoint(
        Icons.storage_outlined,
        'Central Preference Store',
        'PostgreSQL and object storage gather approved Preference Pairs from every AlembraTeam '
            'user, behind the same Gateway the client already uses.',
      ),
      RoadmapPoint(
        Icons.cleaning_services_outlined,
        'Automatic PII and client-name removal',
        'Personal data and client names are removed before any data reaches training.',
      ),
      RoadmapPoint(
        Icons.fact_check_outlined,
        'Data Steward workflow',
        'Role-based approval (or weighted voting) controls which Preference Pairs train the Team '
            'LLM, which prevents weight poisoning.',
      ),
      RoadmapPoint(
        Icons.folder_shared_outlined,
        'Role-scoped long-term memory',
        'A central vector database whose access is scoped by role keeps each client\'s or '
            'project\'s facts isolated from everyone else.',
      ),
      RoadmapPoint(
        Icons.model_training,
        'Scheduled Team LLM training',
        'Unsloth training runs on a schedule, using steward-approved datasets, on your central GPU servers.',
      ),
      RoadmapPoint(
        Icons.speed,
        'Concurrent serving',
        'vLLM or SGLang serves each Team LLM to many users at once, with the same API the client '
            'already uses.',
      ),
      RoadmapPoint(
        Icons.cloud_off_outlined,
        'Outage readiness',
        'Offline Lock, an offline backup packager for weights and preference databases, and '
            'win-rate analytics comparing Team LLMs with frontier models.',
      ),
    ],
    benefits: [
      RoadmapPoint(
        Icons.dns_outlined,
        'One GPU investment for everyone',
        'Training and serving are centralized, so team members need only a laptop or browser.',
      ),
      RoadmapPoint(
        Icons.shield_outlined,
        'Your data stays yours',
        'Self-hosted and 100% open source (Apache 2.0). Your data and model weights never leave '
            'your infrastructure.',
      ),
      RoadmapPoint(
        Icons.trending_up,
        'An asset that grows',
        'Your organization\'s accumulated judgment builds up in models you own and can move to '
            'each new base model.',
      ),
    ],
    requires: 'Central NVIDIA GPU server(s), on-premises or in a private VPC.',
  ),
};

class RoadmapPoint {
  const RoadmapPoint(this.icon, this.title, this.body);

  final IconData icon;
  final String title;
  final String body;
}

class RoadmapInfo {
  const RoadmapInfo({
    required this.product,
    required this.tagline,
    required this.summary,
    required this.epics,
    required this.features,
    required this.benefits,
    required this.requires,
  });

  final ProductConfig product;
  final String tagline;
  final String summary;
  final String epics;
  final List<RoadmapPoint> features;
  final List<RoadmapPoint> benefits;
  final String requires;
}

class RoadmapDialog extends StatelessWidget {
  const RoadmapDialog({super.key, required this.info});

  final RoadmapInfo info;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return AlertDialog(
      key: const Key('roadmap-dialog'),
      icon: Icon(Icons.map_outlined, color: scheme.primary),
      title: Column(
        children: [
          Text(info.product.label),
          const SizedBox(height: 4),
          Text(info.tagline, style: theme.textTheme.titleSmall?.copyWith(color: scheme.onSurfaceVariant)),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: scheme.tertiaryContainer, borderRadius: BorderRadius.circular(8)),
                child: Text(
                  '${info.product.label} is not implemented yet. It is on the Product Roadmap for '
                  'Release ${info.product.release} (${info.epics}). AlembraPro is being fully '
                  'implemented first, so you stay in AlembraPro.',
                  style: TextStyle(color: scheme.onTertiaryContainer),
                ),
              ),
              const SizedBox(height: 16),
              Text(info.summary),
              _heading(context, 'Features'),
              for (final p in info.features) _point(context, p),
              _heading(context, 'Benefits'),
              for (final p in info.benefits) _point(context, p),
              _heading(context, 'Requires'),
              Text(info.requires),
            ],
          ),
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
    );
  }

  Widget _heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
  );

  Widget _point(BuildContext context, RoadmapPoint p) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(p.icon, size: 18, color: theme.colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${p.title}. ',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  TextSpan(text: p.body),
                ],
              ),
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}
