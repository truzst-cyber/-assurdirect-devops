# INFAL198 — TD1 : Technologies DevOps

## Transformation DevOps d'AssurDirect

**Groupe :** Maxence BOGLIOLI– [Prénom NOM] – [Prénom NOM si trinôme]  
**Date :** 7 décembre 2026  
**Solution retenue :** GitLab CI/CD, Docker, AWS ECR et AWS ECS.

## Introduction

AssurDirect est une compagnie d'assurance en ligne dont la DSI compte 120 personnes. Son portail client repose sur un monolithe Java/Spring Boot, un frontend React et des serveurs Linux hébergés sur AWS. Le fonctionnement actuel en silos et les livraisons manuelles entraînent des délais importants, des interruptions de service et des conflits entre équipes. L'objectif est de livrer des changements plus petits, plus fréquemment et avec un niveau de sécurité maîtrisé.

## Partie 1 — Diagnostic culturel et métriques DORA

### 1.1 Analyse des anti-patterns selon CALMS

| Pilier | Dysfonctionnement constaté | Conséquence | Amélioration proposée |
|---|---|---|---|
| **Culture** | Développeurs et exploitants travaillent en silos et se rejettent la responsabilité des incidents. | Conflits, objectifs contradictoires, faible responsabilité collective. | Équipes pluridisciplinaires, objectifs communs et post-mortems sans recherche de coupable. |
| **Automation** | Compilation, procédure Word et déploiement réalisés manuellement. | Erreurs humaines, configuration incohérente, livraisons non reproductibles. | CI/CD, tests automatiques, infrastructure as code et configuration versionnée. |
| **Lean** | Livraison par gros lots à la fin du sprint puis attente de la fenêtre mensuelle. | Files d'attente, délai moyen de six semaines, intégrations risquées. | Petits lots, limitation du travail en cours, intégration quotidienne et livraison à la demande. |
| **Measurement** | Les indicateurs de livraison et de fiabilité ne sont pas décrits dans le cas ; les tests de charge sont semestriels. | Difficulté à objectiver les blocages et les régressions. | Suivre les métriques DORA, les SLO, les taux d'erreur, les temps de réponse et les incidents. |
| **Sharing** | Transmission essentiellement par ticket Jira et procédure Word ; peu de coopération en continu. | Perte de contexte, connaissances concentrées et détection tardive des défauts. | Documentation versionnée, revues croisées, démonstrations, partage des tableaux de bord et retours d'expérience. |

La variable d'environnement absente en production illustre notamment les limites de l'automatisation et le *configuration drift* (écart de configuration entre environnements). La correction consiste à définir les variables attendues, leurs sources et leur validation dans une configuration commune, sans copier les valeurs sensibles dans Git. Les différences légitimes entre Staging et Production restent explicites.

### 1.2 Évaluation des quatre métriques DORA

| Métrique | Situation actuelle | Évaluation qualitative | Objectif proposé à 3–6 mois |
|---|---|---|---|
| **Deployment Frequency** | Une mise en production par mois au maximum selon la fenêtre actuelle, soit environ 12/an si toutes les fenêtres sont utilisées. | Faible | Au moins une livraison par semaine, puis à la demande. |
| **Lead Time for Changes** | Six semaines en moyenne pour livrer une fonctionnalité mineure. Ce délai métier est un proxy, pas une mesure exacte commit → production. | Probablement élevé | Moins d'une semaine entre commit et production. |
| **Change Failure Rate (CFR)** | Un échec connu avec crash et restauration. Nombre total de déploiements inconnu. | Signal préoccupant ; taux non calculable | Moins de 10 % des déploiements nécessitant une intervention corrective. |
| **MTTR** | Quatre heures pour restaurer la version précédente lors du dernier incident. Un seul incident documenté : la moyenne est inconnue. | Rétablissement lent pour ce cas | Moins d'une heure pour les échecs de déploiement. |

Le CFR se calcule par `(déploiements ayant nécessité une intervention corrective / déploiements en production) × 100`. Le MTTR est la moyenne des durées de rétablissement des incidents retenus. Les événements GitLab, les historiques ECS et les alertes CloudWatch permettront de mesurer ces indicateurs avec des horodatages cohérents. Les objectifs ci-dessus sont des cibles internes, pas des résultats acquis ni des seuils officiels DORA.

Le sujet demande les quatre métriques historiques. Le modèle DORA actuel comprend aussi le *deployment rework rate* et utilise le *failed deployment recovery time* pour les échecs de déploiement.

### 1.3 Plan d'action organisationnel

Créer une équipe « DevOps » de quatre personnes pour gérer les tickets entre les Dev et les Ops n'est pas la bonne approche : cela ajoute un silo, un intermédiaire et un nouveau goulot d'étranglement sans résoudre les causes initiales. DevOps est une culture de collaboration et de responsabilité partagée, pas seulement un intitulé de poste.

Nous proposons de constituer des équipes produit pluridisciplinaires et de transformer éventuellement les quatre postes envisagés en une petite équipe plateforme, chargée de fournir des outils communs en libre-service plutôt que de traiter les déploiements un par un.

| Rôle | Évolution proposée |
|---|---|
| Développement | Responsabilité du code, tests, configuration applicative, instrumentation et participation au diagnostic des incidents. |
| Exploitation / Ops | Infrastructure as code, runners, plateforme AWS, disponibilité, observabilité, sauvegardes et procédures de restauration. |
| Sécurité & Qualité | Accompagnement des équipes, règles de sécurité automatisées, threat modeling, contrôles continus et validation des exceptions. |
| Équipe plateforme (facultative) | Modèles CI/CD, environnements standardisés, documentation et services en libre-service. Pas de file d'attente de tickets pour chaque release. |
| Équipe produit | Responsabilité collective de la qualité, du fonctionnement en production et des indicateurs de livraison. |

**Trajectoire proposée :**

1. Semaines 1–2 : diagnostic commun, cartographie du flux de valeur, mesure initiale DORA et post-mortem de l'incident.
2. Semaines 3–6 : branche principale protégée, intégration fréquente, automatisation Maven et tests, contrôles DevSecOps en CI.
3. Semaines 7–10 : conteneurisation, Staging automatique, déploiement progressif et exercices de restauration.
4. À partir de la semaine 11 : ouverture progressive des déploiements en journée, suivi DORA mensuel, amélioration continue et astreinte coordonnée selon les besoins du service.

Les audits et tests de charge approfondis restent utiles ; ils sont complétés par des contrôles récurrents, non remplacés par les seuls scanners du pipeline.

## Partie 2 — Stratégie Git et déploiement

### 2.1 Workflow Git

Les branches personnelles maintenues pendant trois semaines entraînent un **merge hell** : conflits complexes, divergences de code, intégration tardive et découverte simultanée de nombreux défauts. Les corrections deviennent difficiles à isoler.

Nous recommandons le **Trunk-Based Development** avec une branche `main` protégée et des branches de travail courtes (quelques heures à un ou deux jours). Chaque changement fait l'objet d'une Merge Request, d'une revue et d'un pipeline automatique. Les fonctionnalités incomplètes peuvent être désactivées par des feature flags. La branche `main` doit rester livrable.

```mermaid
flowchart LR
    A[main stable] --> B[Branche courte]
    B --> C[Commits petits et fréquents]
    C --> D[Merge Request]
    D --> E[Pipeline CI et revue]
    E --> F{Contrôles OK ?}
    F -->|Non| C
    F -->|Oui| G[Fusion dans main]
    G --> H[Pipeline de livraison]
```

Les pushes directs sur `main` sont interdits, les approbations et la réussite du pipeline sont exigées avant fusion. Les corrections urgentes passent par le même circuit, avec revue accélérée si nécessaire. Les paramètres GitLab doivent être configurés pour empêcher le contournement de ces règles.

### 2.2 Stratégie de déploiement

Nous choisissons un **Rolling Update** sur AWS ECS, avec au moins deux instances du backend derrière un Application Load Balancer (ALB), réparties entre zones de disponibilité. Contrairement à Recreate, les anciennes tâches restent disponibles jusqu'à ce que les nouvelles soient en bonne santé.

| Stratégie | Avantage | Limite |
|---|---|---|
| Recreate | Simple | Interruption de service à chaque remplacement. |
| Rolling Update (retenue) | Remplacement progressif, capacité temporaire et pas de coupure planifiée. | Coexistence temporaire de versions ; compatibilité nécessaire. |
| Blue/Green | Bascule de trafic et retour rapide vers l'ancien environnement. | Deux ensembles de ressources, coût et configuration supplémentaires. |
| Canary | Exposition progressive d'une faible part du trafic, utile pour limiter le risque. | Routage, observabilité et critères de promotion plus complexes. |

```mermaid
flowchart TB
    U[Clients] --> ALB[Application Load Balancer]
    ALB --> A[Ancienne version v1 - saine]
    ALB --> B[Nouvelle version v2 - après health check]
    A --> DB[(Base métier)]
    B --> DB
    C[ECS - Rolling Update] -. Remplace progressivement .-> A
    C -. Démarre et contrôle .-> B
```

Paramétrage : `minimumHealthyPercent=100`, `maximumPercent=200`, deux tâches minimum, contrôles de santé ALB et applicatifs, arrêt gracieux et circuit breaker avec rollback activé. Si une nouvelle tâche ne démarre pas ou échoue aux contrôles de santé, ECS peut restaurer la dernière version stable. Le pipeline vérifie ensuite l'état réellement déployé. Un test de fumée (*smoke test*) échoué déclenche également une tentative de restauration dans le script fourni.

La continuité nécessite des ressources suffisantes, des sessions sans dépendance à une instance, une gestion centralisée de la configuration et des migrations de base compatibles avec les versions N et N-1 (stratégie *expand/contract*). Un rollback applicatif ne restaure pas automatiquement la base de données. Le frontend React n'est pas concerné par le pipeline backend demandé ; il doit rester compatible avec les versions coexistantes de l'API.

## Partie 3 — Conception du pipeline CI/CD

### 3.1 Diagramme du pipeline

```mermaid
flowchart TD
    G[Git : Merge Request ou push main] --> B[Build : Maven package]
    G --> U[JUnit : tests unitaires]
    G --> I[Tests d'intégration : PostgreSQL]
    G --> Q[Qualité : PMD]
    G --> S[SAST : Semgrep]
    G --> K[Secrets : Gitleaks]
    B --> A[Artefact : app.jar]
    A --> V[SCA : Trivy]
    A --> J{Tous les jobs réussis ?}
    U --> J
    I --> J
    Q --> J
    S --> J
    K --> J
    V --> J
    J -->|Non| X[Pipeline bloqué]
    J -->|Oui| M{Branche main ?}
    M -->|Non : MR| R[CI validée pour la revue]
    M -->|Oui| D[Build Docker et push AWS ECR]
    D --> H[Image identifiée par digest SHA-256]
    H --> ST[Déploiement Staging automatique]
    ST --> T{Health check et smoke test OK ?}
    T -->|Non| Z[Échec : rollback / diagnostic]
    T -->|Oui| P{Validation humaine}
    P -->|En attente| W[Pas de mise en production]
    P -->|Validée| PR[Déploiement Production du même digest]
    PR --> F{Health check et smoke test OK ?}
    F -->|Oui| OK[Release réussie]
    F -->|Non| Z
```

Le graphe est un DAG : `needs: []` autorise les jobs indépendants à démarrer sans attendre la fin du stage `build`. Trivy attend le JAR, et la publication attend toutes les vérifications. Le parallélisme effectif dépend du nombre de runners disponibles.

### 3.2 Stages et jobs

| Stage | Job GitLab | Fonction | Dépendance |
|---|---|---|---|
| `build` | `build_app` | Compile et produit le JAR exécutable. | Aucune |
| `verify` | `unit_tests` | Lance les tests JUnit/Surefire et publie le rapport. | Aucune |
| `verify` | `integration_tests` | Démarre PostgreSQL et lance les tests Failsafe. | Aucune |
| `verify` | `code_quality` | Détecte les violations de qualité PMD. | Aucune |
| `verify` | `sast` | Recherche des vulnérabilités dans le code Java. | Aucune |
| `verify` | `secret_detection` | Recherche les secrets dans l'historique Git. | Aucune |
| `verify` | `sca_dependencies` | Analyse les dépendances Java, notamment les JAR et le POM. Bloque les vulnérabilités HIGH/CRITICAL. | `build_app` |
| `publish` | `build_push_image` | Construit l'image Docker, la pousse dans AWS ECR et conserve son digest immuable. | Tous les jobs CI |
| `staging` | `deploy_staging` | Déploie l'image, vérifie ECS et effectue un smoke test. | `build_push_image` |
| `production` | `deploy_production` | Déploie exactement l'image testée, après action humaine. | `deploy_staging` et digest de `build_push_image` |

Tous les contrôles sont bloquants. Les Merge Requests exécutent uniquement l'intégration continue ; un push sur `main` (normalement résultant d'une fusion) exécute aussi la livraison. Le déploiement en production nécessite un clic manuel dans GitLab et ne peut pas commencer avant la réussite du Staging : c'est de la **Continuous Delivery**, et non du Continuous Deployment en production.

### 3.3 Fichier GitLab CI/CD

Le fichier complet se trouve à la racine du dépôt : [`.gitlab-ci.yml`](.gitlab-ci.yml).

Le registre fictif `registry.assurdirect.fr` du squelette est remplacé par le véritable format ECR : `<AWS_ACCOUNT_ID>.dkr.ecr.<AWS_DEFAULT_REGION>.amazonaws.com/portail-backend`. Le tag contient le commit et l'identifiant du job ; le déploiement utilise le digest, et non un tag susceptible d'être déplacé. Le JAR Spring Boot exécutable est retenu conformément au squelette (`target/*.jar`), bien que l'application historique soit livrée en WAR. Le projet devra être configuré pour générer ce JAR ; à défaut, le Dockerfile et le build seront à adapter au WAR.

### 3.4 DevSecOps — Shift-Left

- PMD : contrôle des défauts de qualité et mauvaises pratiques de code.
- Semgrep : analyse statique des sources (SAST), par exemple pour repérer des constructions Java risquées.
- Trivy : analyse des dépendances (SCA), par exemple pour identifier une version vulnérable de Log4j.
- Gitleaks : recherche de secrets dans les commits, y compris les secrets supprimés du code courant ; en cas de fuite, révoquer et remplacer le secret, pas seulement effacer la ligne.
- AWS OIDC : identifiants STS temporaires ; aucune clé AWS permanente dans GitLab.
- Docker : processus non root et image minimale de runtime Java ; contexte de build limité au JAR.
- Séparation des rôles et environnements, journalisation, protection de la branche `main` et des déploiements.

En production réelle, ajouter un scan de l'image Docker (OS et bibliothèques), par exemple avant promotion via Trivy ou ECR/Inspector, une SBOM, la signature des images, le scan IaC, des tests DAST en Staging et des tests de charge. Les scanners ne garantissent pas l'absence de vulnérabilités ; les règles et versions des outils doivent être révisées, idéalement avec des images de CI épinglées par digest.

## Mise en œuvre et prérequis

### Structure du dépôt

```text
assurdirect-devops/
├── README.md
├── .gitlab-ci.yml
├── Dockerfile
├── .dockerignore
├── .gitignore
└── ci/
    └── deploy-ecs.sh
```

**Périmètre du TD :** aucun code source Java, `pom.xml`, accès GitLab ni compte AWS n'est fourni. Le dépôt contient la conception et la configuration du pipeline, pas l'application AssurDirect. Son exécution de bout en bout nécessite de placer le projet Maven à la racine (ou d'ajuster les chemins) et de provisionner les services ci-dessous.

### Préparation du projet Java

- Java 17, Maven, Spring Boot avec empaquetage JAR exécutable (un seul JAR sous `target/`).
- Tests unitaires Surefire, par exemple `*Test.java` ; tests d'intégration Failsafe, par exemple `*IT.java`. Adapter les conventions et la configuration Maven si les tests existants utilisent d'autres noms ou phases de cycle de vie. Le pipeline appelle directement les goals Failsafe, adaptés aux tests Spring Boot qui démarrent leur propre contexte.
- Le profil `test` doit lire `SPRING_DATASOURCE_*`. La base PostgreSQL 16 est éphémère, sans données client, isolée par job ; l'authentification `trust` ne doit jamais être utilisée en environnement partagé ou métier.
- Endpoint Spring Boot Actuator `/actuator/health` retournant `{"status":"UP"}` pour le contrôle de santé ; accès limité au réseau attendu.

### Variables GitLab (Settings > CI/CD > Variables)

| Variable | Portée | Exemple / usage |
|---|---|---|
| `AWS_ACCOUNT_ID` | `*` | Identifiant du compte AWS (12 chiffres). |
| `AWS_DEFAULT_REGION` | `*` | `eu-west-3` (valeur par défaut dans le YAML). |
| `ECR_REPOSITORY` | `*` | `portail-backend` (valeur par défaut dans le YAML). |
| `AWS_ROLE_ECR` | `*` | ARN du rôle IAM de publication ECR. |
| `AWS_ROLE_ARN` | `staging` | ARN du rôle IAM de déploiement Staging. |
| `AWS_ROLE_ARN` | `production` | ARN du rôle IAM de déploiement Production. |
| `ECS_CLUSTER` | `staging` / `production` | Nom du cluster correspondant. |
| `ECS_SERVICE` | `staging` / `production` | Nom du service correspondant. |
| `ECS_CONTAINER` | `staging` / `production` | Nom du conteneur dans la task definition (ex. `backend`). |
| `HEALTH_URL` | `staging` / `production` | URL HTTPS de santé accessible depuis le runner. |

Créer deux entrées distinctes pour chaque variable à portée d'environnement. Ne pas créer de variable globale `AWS_ROLE_ARN` afin de ne pas écraser la valeur du job de publication. Protéger les variables AWS et ne pas activer leur disponibilité sur des MR non fiables. Les secrets applicatifs sont injectés depuis AWS Secrets Manager ou SSM Parameter Store via la task definition ECS et ne transitent pas par le dépôt.

### Prérequis GitLab et AWS

1. Créer le dépôt GitLab et protéger `main` ; interdire les pushes directs, imposer revue et pipeline réussi, configurer la protection de l'environnement `production` et les personnes autorisées à déployer selon l'offre GitLab. Activer la prévention des déploiements obsolètes et protéger les fichiers CI via revue obligatoire. Les `resource_group` sérialisent les déploiements par environnement.
2. Mettre à disposition des runners Docker pour les tests et scanners. Le job PostgreSQL doit disposer d'un réseau isolé par build. Pour la publication, prévoir un runner dédié et protégé portant le tag `docker-privileged`, avec Docker-in-Docker TLS, mode privilégié et volume `/certs/client` isolé par job. Ne pas partager ce runner avec des projets non fiables. En contexte réel, préférer une solution de build rootless quand possible.
3. Créer le registre ECR privé avec tags immuables, politique de rétention préservant les images utilisées par les services et celles nécessaires au rollback. Autoriser `ecr:GetAuthorizationToken`, les actions de push et `ecr:DescribeImages` au rôle de publication ; autoriser la lecture au rôle d'exécution ECS.
4. Créer un fournisseur OIDC IAM pour l'instance GitLab, audience `sts.amazonaws.com`. Restreindre les relations de confiance au projet et à la branche protégée `main`. Séparer les rôles ECR/Staging/Production, limiter les permissions aux services et task definitions concernés, ainsi que `iam:PassRole` aux rôles de tâches nécessaires. Une relation de confiance fondée uniquement sur la branche ne constitue pas à elle seule une isolation entre jobs : les revues de la configuration CI et les autorisations de déploiement restent indispensables.
5. Préprovisionner les clusters et services ECS, ALB, groupes cibles, réseau, logs et paramètres de santé. Les services doivent déjà disposer d'une révision saine, d'au moins deux tâches, du contrôleur ECS rolling, d'une capacité de 100–200 % et d'un circuit breaker avec rollback. Les runners doivent pouvoir joindre les API AWS, les dépôts d'images, Maven Central, les bases de vulnérabilités et les URL de santé.
6. Configurer les alertes CloudWatch et une procédure de rollback indépendante (révision de task definition précédente, contrôle de santé, analyse des logs). En cas de timeout ECS, le job échoue et l'exploitant vérifie la situation avant une nouvelle action ; un timeout ne prouve pas qu'un rollback a abouti.
7. Valider le YAML dans GitLab **Build > Pipeline editor > Validate** et exécuter une première MR de test. Vérifier ensuite une livraison Staging, un échec volontaire du smoke test dans un environnement isolé et une approbation manuelle de Production. La release conservée par GitLab expire après 30 jours ; au-delà, relancer une livraison contrôlée.

### Import dans GitLab

Créer un projet GitLab vide, sans README initial, puis depuis le dossier extrait :

```bash
git init -b main
git add .
git commit -m "TD1 INFAL198 - conception DevOps AssurDirect"
git remote add origin https://gitlab.com/VOTRE-GROUPE/assurdirect-devops.git
git push -u origin main
```

Remplacer `VOTRE-GROUPE` par l'espace de noms GitLab réel et renseigner les membres du groupe en haut du README. Si le projet contient déjà un historique Git, ajouter les fichiers dans une branche de travail plutôt que réinitialiser le dépôt.

## Conclusion

Cette transformation remplace les livraisons manuelles et mensuelles par un flux collaboratif, reproductible et sécurisé. Les petites modifications, les vérifications automatisées et les déploiements progressifs réduisent les risques et les temps d'attente. La validation humaine en production répond à l'exigence de gouvernance d'AssurDirect sans réintroduire un silo de déploiement. Les gains effectifs devront être mesurés après mise en place, grâce aux métriques DORA et aux indicateurs de fiabilité.

## Références techniques

- [DORA — Software delivery performance metrics](https://dora.dev/guides/dora-metrics/)
- [GitLab — CI/CD YAML syntax reference](https://docs.gitlab.com/ci/yaml/)
- [GitLab — Configuration OIDC AWS](https://docs.gitlab.com/ci/cloud_services/aws/)
- [GitLab — Docker-in-Docker](https://docs.gitlab.com/ci/docker/docker_in_docker/)
- [GitLab — Environnements protégés](https://docs.gitlab.com/ci/environments/protected_environments/)
- [AWS — ECS Rolling Update](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/deployment-type-ecs.html)
- [AWS — ECS deployment circuit breaker](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/deployment-circuit-breaker.html)
- [Maven — Failsafe](https://maven.apache.org/surefire/maven-failsafe-plugin/)
- [Maven — PMD](https://maven.apache.org/plugins/maven-pmd-plugin/)
- [Semgrep](https://semgrep.dev/docs/)
- [Gitleaks](https://github.com/gitleaks/gitleaks)
- [Trivy — Java](https://trivy.dev/docs/latest/guide/coverage/language/java/)
